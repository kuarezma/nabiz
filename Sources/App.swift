import ServiceManagement
import SwiftUI

enum Metric: String, CaseIterable, Identifiable {
    case cpu = "CPU", memory = "Bellek", disk = "Disk", network = "Ağ", power = "Güç"
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .cpu: return Color(red: 0.39, green: 0.40, blue: 0.95)
        case .memory: return Color(red: 0.66, green: 0.33, blue: 0.97)
        case .disk: return Color(red: 0.96, green: 0.58, blue: 0.11)
        case .network: return Color(red: 0.05, green: 0.68, blue: 0.67)
        case .power: return Color(red: 0.13, green: 0.73, blue: 0.37)
        }
    }

    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .disk: return "internaldrive"
        case .network: return "network"
        case .power: return "bolt.fill"
        }
    }

    func value(_ app: AppUsage) -> Double {
        switch self {
        case .cpu: return app.cpu
        case .memory: return Double(app.memory)
        case .disk: return app.disk
        case .network: return app.network
        case .power: return app.power
        }
    }

    func text(_ app: AppUsage) -> String {
        switch self {
        case .cpu: return Format.percent(app.cpu)
        case .memory: return Format.bytes(Double(app.memory))
        case .disk: return app.limitedCount == app.count ? "—" : Format.rate(app.disk)
        case .network: return Format.rate(app.network)
        case .power: return app.limitedCount == app.count ? "—" : Format.watts(app.power)
        }
    }
}

enum Format {
    private static let locale = Locale(identifier: "tr_TR")
    static func percent(_ value: Double) -> String { "%" + String(format: "%.1f", locale: locale, value) }

    static func bytes(_ value: Double) -> String {
        var amount = value
        var unit = 0
        let units = ["B", "KB", "MB", "GB", "TB"]
        while amount >= 1000, unit < units.count - 1 { amount /= 1024; unit += 1 }
        let digits = unit >= 3 ? 2 : (unit == 2 && amount < 100 ? 1 : 0)
        return String(format: "%.\(digits)f %@", locale: locale, amount, units[unit])
    }

    static func rate(_ value: Double) -> String { value < 1 ? "0" : bytes(value) + "/sn" }

    static func watts(_ value: Double) -> String {
        if value < 0.001 { return "0" }
        return value < 1 ? String(format: "%.0f mW", value * 1000) : String(format: "%.2f W", locale: locale, value)
    }
}

final class Store: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published var history: [Metric: [Double]] = [:]
    @Published var paused = false { didSet { if !paused { tick() } } }
    @Published var ready = false

    private let sampler = Sampler()
    private let queue = DispatchQueue(label: "nabiz.sampler", qos: .utility)
    private var timer: Timer?

    /// Menü paneli açılınca bekletmeden ölç.
    func refresh() {
        lastSample = .distantPast
        DispatchQueue.main.async { self.tick() }
    }
    private var busy = false
    private var samples = 0
    private var lastSample = Date.distantPast

    init() {
        tick()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.tick() }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        guard !paused, !busy else { return }
        // Pencere ve panel kapalıyken 10 saniyede bir ölç: uygulama sürekli açık kalıyor.
        let visible = NSApp?.windows.contains {
            $0.isVisible && $0.occlusionState.contains(.visible) && $0.frame.height > 100
        } ?? true
        guard visible || Date().timeIntervalSince(lastSample) >= 10 else { return }
        lastSample = Date()
        busy = true
        queue.async {
            let snapshot = self.sampler.sample()
            DispatchQueue.main.async {
                self.busy = false
                self.samples += 1
                self.snapshot = snapshot
                guard self.samples > 1 else { return }   // ilk ölçümde oran yok
                self.ready = true
                let s = snapshot.system
                self.push(.cpu, s.cpu)
                self.push(.memory, Double(s.memoryUsed))
                self.push(.disk, s.diskRead + s.diskWrite)
                self.push(.network, s.netIn + s.netOut)
                self.push(.power, s.power)
            }
        }
    }

    private func push(_ metric: Metric, _ value: Double) {
        history[metric, default: []].append(value)
        if history[metric]!.count > 40 { history[metric]!.removeFirst() }
    }
}

@main
struct NabizApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    @StateObject private var store = Store()

    var body: some Scene {
        Window("Nabız", id: "main") {
            ContentView(store: store)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 720)

        MenuBarExtra("Nabız", systemImage: "waveform.path.ecg") {
            MenuPanel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Kurulum için: `Nabiz --register-login` oturum açma öğesini kaydeder ve çıkar.
        if CommandLine.arguments.contains("--register-login") {
            do { try SMAppService.mainApp.register() } catch { print("hata: \(error.localizedDescription)") }
            print("durum: \(SMAppService.mainApp.status == .enabled ? "etkin" : "etkin değil (\(SMAppService.mainApp.status.rawValue))")")
            exit(0)
        }
        // Oturum açılışında yalnız menü çubuğunda başla, pencere açma.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == keyAELaunchedAsLogInItem {
            DispatchQueue.main.async {
                NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }.forEach { $0.close() }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
