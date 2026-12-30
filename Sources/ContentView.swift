import SwiftUI

private let columnWidth: CGFloat = 112

struct ContentView: View {
    @ObservedObject var store: Store
    @State private var sort = Metric.memory
    @State private var appsOnly = true
    @State private var search = ""

    private var rows: [AppUsage] {
        store.snapshot.apps
            .filter { (!appsOnly || $0.isApp) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
            .sorted { (sort.value($0), $1.name) > (sort.value($1), $0.name) }
    }

    var body: some View {
        VStack(spacing: 14) {
            toolbar
            HStack(spacing: 12) {
                ForEach(Metric.allCases) { metric in
                    Button { sort = metric } label: {
                        Card(metric: metric, system: store.snapshot.system,
                             history: store.history[metric] ?? [], selected: sort == metric)
                    }
                    .buttonStyle(.plain)
                }
            }
            table
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
        .padding(.top, 12)
        .frame(minWidth: 940, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea(edges: .top)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Text("Nabız").font(.system(size: 18, weight: .bold, design: .rounded))
                .padding(.leading, 70)   // pencere düğmeleri için boşluk
            if let battery = store.snapshot.system.battery {
                let s = store.snapshot.system
                Label("%\(battery) · \(s.charging ? "Şarj oluyor" : s.onAC ? "Adaptörde" : "Pilde")",
                      systemImage: s.charging ? "battery.100.bolt" : "battery.75")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
            }
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Uygulama ara", text: $search).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).frame(width: 190, height: 30)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.06)))

            HStack(spacing: 2) {
                segment("Uygulamalar", active: appsOnly) { appsOnly = true }
                segment("Tüm işlemler", active: !appsOnly) { appsOnly = false }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.06)))

            Button { store.paused.toggle() } label: {
                Image(systemName: store.paused ? "play.fill" : "pause.fill")
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 9).fill(
                        LinearGradient(colors: [Metric.cpu.color, Metric.memory.color],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)))
            }
            .buttonStyle(.plain)
            .help(store.paused ? "Ölçüme devam et" : "Ölçümü duraklat")
        }
    }

    private func segment(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .regular))
                .padding(.horizontal, 11).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 7)
                    .fill(active ? Color(nsColor: .controlBackgroundColor) : .clear)
                    .shadow(color: .black.opacity(active ? 0.12 : 0), radius: 2, y: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var table: some View {
        let list = rows
        let peaks = Dictionary(uniqueKeysWithValues: Metric.allCases.map { m in (m, list.map(m.value).max() ?? 0) })
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("\(appsOnly ? "Uygulama" : "İşlem grubu") (\(list.count))")
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(Metric.allCases) { metric in
                    Button { sort = metric } label: {
                        HStack(spacing: 3) {
                            if sort == metric { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
                            Text(metric.rawValue)
                        }
                        .foregroundStyle(sort == metric ? metric.color : .secondary)
                        .frame(width: columnWidth, alignment: .trailing)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14).padding(.vertical, 9)
            Divider().opacity(0.6)

            if !store.ready {
                ProgressView("Ölçülüyor…").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(list) { Row(app: $0, sort: sort, peaks: peaks) }
                    }
                    .padding(6)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.07)))
    }
}

private struct Card: View {
    let metric: Metric
    let system: SystemStats
    let history: [Double]
    let selected: Bool

    private var value: String {
        switch metric {
        case .cpu: return Format.percent(system.cpu)
        case .memory: return Format.bytes(Double(system.memoryUsed))
        case .disk: return Format.rate(system.diskRead + system.diskWrite)
        case .network: return Format.rate(system.netIn + system.netOut)
        case .power: return Format.watts(system.power)
        }
    }

    private var detail: String {
        switch metric {
        case .cpu: return "\(ProcessInfo.processInfo.activeProcessorCount) çekirdek"
        case .memory: return "Toplam \(Format.bytes(Double(system.memoryTotal)))"
        case .disk: return "O \(Format.rate(system.diskRead)) · Y \(Format.rate(system.diskWrite))"
        case .network: return "↓ \(Format.rate(system.netIn)) · ↑ \(Format.rate(system.netOut))"
        case .power: return "İşlemlerin CPU enerjisi"
        }
    }

    private var ceiling: Double {
        switch metric {
        case .cpu: return 100
        case .memory: return Double(system.memoryTotal)
        default: return max(history.max() ?? 0, metric == .power ? 1 : 100_000)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(metric.rawValue, systemImage: metric.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(metric.color)
            Text(value)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Sparkline(values: history, ceiling: ceiling, color: metric.color).frame(height: 28)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .strokeBorder(selected ? metric.color : Color.primary.opacity(0.07), lineWidth: selected ? 1.5 : 1))
        .contentShape(Rectangle())
    }
}

private struct Sparkline: View {
    let values: [Double]
    let ceiling: Double
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count > 1, ceiling > 0 else { return }
            let step = size.width / 39
            var line = Path()
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: size.width - CGFloat(values.count - 1 - index) * step,
                                    y: size.height - 1 - CGFloat(min(value / ceiling, 1)) * (size.height - 2))
                if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: size.width - CGFloat(values.count - 1) * step, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.28), color.opacity(0.02)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(color), lineWidth: 1.5)
        }
    }
}

enum Icons {
    static var cache: [String: NSImage] = [:]
    static func image(_ path: String) -> NSImage {
        if let cached = cache[path] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        cache[path] = icon
        return icon
    }
}

private struct Row: View {
    let app: AppUsage
    let sort: Metric
    let peaks: [Metric: Double]
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                if let path = app.bundlePath {
                    Image(nsImage: Icons.image(path)).resizable().frame(width: 26, height: 26)
                } else {
                    Image(systemName: "gearshape.fill").foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text("\(app.count) işlem").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(Metric.allCases) { metric in
                let peak = peaks[metric] ?? 0
                let share = peak > 0 ? metric.value(app) / peak : 0
                VStack(alignment: .trailing, spacing: 3) {
                    Text(metric.text(app))
                        .font(.system(size: 12, weight: sort == metric ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(metric.value(app) > 0 ? .primary : .tertiary)
                    Capsule().fill(metric.color.opacity(sort == metric ? 0.9 : 0.4))
                        .frame(width: CGFloat(min(share, 1)) * 64, height: 3)
                        .frame(width: 64, alignment: .trailing)
                }
                .frame(width: columnWidth, alignment: .trailing)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(hovering ? 0.05 : 0)))
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .contextMenu { TerminateMenu(app: app) }
        .help(app.limitedCount > 0 ? "\(app.limitedCount) sistem işleminin disk ve güç değeri yönetici izni olmadan okunamıyor" : app.bundlePath ?? app.name)
    }
}
