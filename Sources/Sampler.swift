import Darwin
import Foundation
import IOKit.ps

struct ProcSample {
    let pid: pid_t
    var cpu = 0.0          // tek çekirdek = %100 (Etkinlik Monitörü ile aynı)
    var memory: UInt64 = 0
    var disk = 0.0         // bayt/sn
    var network = 0.0      // bayt/sn
    var power = 0.0        // watt (CPU enerjisi)
    var limited = false    // başka kullanıcıya ait süreç: disk ve güç okunamaz
}

struct AppUsage: Identifiable {
    let id: String         // .app yolu ya da süreç adı
    let name: String
    let bundlePath: String?
    var count = 0
    var pids: [pid_t] = []
    var cpu = 0.0
    var memory: UInt64 = 0
    var disk = 0.0
    var network = 0.0
    var power = 0.0
    var limitedCount = 0
    var isApp: Bool { bundlePath != nil }
}

struct SystemStats {
    var cpu = 0.0          // 0...100, tüm çekirdekler
    var memoryUsed: UInt64 = 0
    var memoryTotal = ProcessInfo.processInfo.physicalMemory
    var diskRead = 0.0
    var diskWrite = 0.0
    var netIn = 0.0
    var netOut = 0.0
    var power = 0.0
    var battery: Int?
    var charging = false
    var onAC = false
}

struct Snapshot {
    var apps: [AppUsage] = []
    var system = SystemStats()
}

/// Ardışık iki ölçüm arasındaki farktan oran hesaplar. Tek bir kuyruktan çağrılmalı.
final class Sampler {
    private struct Counters {
        var start: UInt64 = 0
        var cpuSeconds = 0.0
        var read: UInt64 = 0
        var written: UInt64 = 0
        var energy: UInt64 = 0
        var limited = false
    }

    private var previous: [pid_t: Counters] = [:]
    private var previousNet: [pid_t: (UInt64, UInt64)] = [:]
    private var previousTicks: (busy: UInt64, total: UInt64)?
    private var previousTime: TimeInterval?

    private let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1e9
    }()

    private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t
    /// macOS'un "bu süreçten hangi uygulama sorumlu" bilgisi (XPC yardımcıları için şart).
    private let responsibleFor: ResponsibleFn? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: ResponsibleFn.self)
    }()

    func sample() -> Snapshot {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = previousTime.map { now - $0 }
        previousTime = now

        let table = processTable()
        let net = networkCounters()
        var current: [pid_t: Counters] = [:]
        var samples: [ProcSample] = []
        var system = SystemStats()

        for (pid, row) in table {
            var sample = ProcSample(pid: pid)
            var counters = Counters()
            if let usage = rusage(pid) {
                counters.start = usage.ri_proc_start_abstime
                counters.cpuSeconds = Double(usage.ri_user_time + usage.ri_system_time) * secondsPerTick
                counters.read = usage.ri_diskio_bytesread
                counters.written = usage.ri_diskio_byteswritten
                counters.energy = usage.ri_energy_nj
                sample.memory = usage.ri_phys_footprint
            } else {
                counters.cpuSeconds = row.cpuSeconds
                counters.limited = true
                sample.memory = row.rss
                sample.limited = true
            }
            current[pid] = counters

            if let dt = elapsed, dt > 0, let old = previous[pid],
               old.start == counters.start, old.limited == counters.limited {
                sample.cpu = max(0, counters.cpuSeconds - old.cpuSeconds) / dt * 100
                let read = Double(delta(counters.read, old.read)) / dt
                let written = Double(delta(counters.written, old.written)) / dt
                sample.disk = read + written
                sample.power = Double(delta(counters.energy, old.energy)) / 1e9 / dt
                system.diskRead += read
                system.diskWrite += written
                system.power += sample.power
            }
            if let dt = elapsed, dt > 0, let bytes = net[pid], let old = previousNet[pid] {
                let down = Double(delta(bytes.0, old.0)) / dt
                let up = Double(delta(bytes.1, old.1)) / dt
                sample.network = down + up
                system.netIn += down
                system.netOut += up
            }
            samples.append(sample)
        }
        previous = current
        previousNet = net

        system.cpu = systemCPU()
        system.memoryUsed = systemMemory()
        readBattery(&system)
        return Snapshot(apps: group(samples, table: table), system: system)
    }

    private func delta(_ new: UInt64, _ old: UInt64) -> UInt64 { new >= old ? new - old : 0 }

    // MARK: - Gruplama

    private func group(_ samples: [ProcSample], table: [pid_t: Row]) -> [AppUsage] {
        var paths: [pid_t: String] = [:]
        func path(_ pid: pid_t) -> String {
            if let cached = paths[pid] { return cached }
            var buffer = [CChar](repeating: 0, count: 4096)
            let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
            let result = length > 0 ? String(cString: buffer) : (table[pid]?.command ?? "")
            paths[pid] = result
            return result
        }

        /// Süreçten yukarı doğru çıkar; en üstteki .app paketi kazanır.
        func topBundle(from pid: pid_t) -> String? {
            var found: String?
            var current = pid
            var seen: Set<pid_t> = []
            while current > 1, seen.insert(current).inserted {
                if let bundle = Self.outermostBundle(path(current)) { found = bundle }
                current = table[current]?.ppid ?? 0
            }
            return found
        }

        var groups: [String: AppUsage] = [:]
        for sample in samples {
            var owner = responsibleFor?(sample.pid) ?? sample.pid
            if owner <= 1 || table[owner] == nil { owner = sample.pid }
            let bundle = topBundle(from: owner) ?? topBundle(from: sample.pid)

            let key: String, name: String
            if let bundle {
                key = bundle
                name = Self.displayName(bundle)
            } else {
                name = (path(owner) as NSString).lastPathComponent
                key = name
            }
            var app = groups[key] ?? AppUsage(id: key, name: name.isEmpty ? "pid \(sample.pid)" : name, bundlePath: bundle)
            app.count += 1
            app.pids.append(sample.pid)
            app.cpu += sample.cpu
            app.memory += sample.memory
            app.disk += sample.disk
            app.network += sample.network
            app.power += sample.power
            if sample.limited { app.limitedCount += 1 }
            groups[key] = app
        }
        return Array(groups.values)
    }

    static func outermostBundle(_ path: String) -> String? {
        guard let range = path.range(of: ".app/") else { return nil }
        return String(path[..<range.lowerBound]) + ".app"
    }

    private static var names: [String: String] = [:]
    private static func displayName(_ bundle: String) -> String {
        if let cached = names[bundle] { return cached }
        var name = FileManager.default.displayName(atPath: bundle)
        if name.hasSuffix(".app") { name.removeLast(4) }
        names[bundle] = name
        return name
    }

    // MARK: - Kaynaklar

    private struct Row {
        let ppid: pid_t
        let rss: UInt64
        let cpuSeconds: Double
        let command: String
    }

    /// `ps` setuid root olduğu için başka kullanıcıların süreçlerinde de CPU ve RAM verir.
    private func processTable() -> [pid_t: Row] {
        var rows: [pid_t: Row] = [:]
        for line in run("/bin/ps", ["-axo", "pid=,ppid=,rss=,time=,comm="]).split(separator: "\n") {
            let fields = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard fields.count == 5, let pid = pid_t(fields[0]), let ppid = pid_t(fields[1]),
                  let rss = UInt64(fields[2]) else { continue }
            let seconds = fields[3].split(whereSeparator: { $0 == ":" || $0 == "-" })
                .reduce(0.0) { $0 * 60 + (Double($1.replacingOccurrences(of: ",", with: ".")) ?? 0) }
            rows[pid] = Row(ppid: ppid, rss: rss * 1024, cpuSeconds: seconds, command: String(fields[4]))
        }
        return rows
    }

    private func networkCounters() -> [pid_t: (UInt64, UInt64)] {
        var result: [pid_t: (UInt64, UInt64)] = [:]
        for line in run("/usr/bin/nettop", ["-P", "-x", "-n", "-L", "1", "-J", "bytes_in,bytes_out"]).split(separator: "\n") {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 3, let dot = fields[0].lastIndex(of: "."),
                  let pid = pid_t(fields[0][fields[0].index(after: dot)...]),
                  let down = UInt64(fields[1]), let up = UInt64(fields[2]) else { continue }
            result[pid] = (down, up)
        }
        return result
    }

    private func run(_ tool: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.environment = ["LC_ALL": "en_US.UTF-8"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private func rusage(_ pid: pid_t) -> rusage_info_v6? {
        var info = rusage_info_v6()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
            }
        }
        return status == 0 ? info : nil
    }

    private func systemCPU() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return 0 }
        let ticks = info.cpu_ticks
        let busy = UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3)
        let total = busy + UInt64(ticks.2)
        defer { previousTicks = (busy, total) }
        guard let old = previousTicks, total > old.total else { return 0 }
        return Double(delta(busy, old.busy)) / Double(total - old.total) * 100
    }

    /// Etkinlik Monitörü'ndeki "Kullanılan Bellek": uygulama + kablolu + sıkıştırılmış.
    private func systemMemory() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return 0 }
        let pages = delta(UInt64(stats.internal_page_count), UInt64(stats.purgeable_count))
            + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return pages * UInt64(getpagesize())
    }

    private func readBattery(_ system: inout SystemStats) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let level = data[kIOPSCurrentCapacityKey] as? Int else { continue }
            system.battery = level
            system.charging = data[kIOPSIsChargingKey] as? Bool ?? false
            system.onAC = data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        }
    }
}
