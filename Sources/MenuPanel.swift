import ServiceManagement
import SwiftUI

/// Menü çubuğu paneli: seçilen ölçüye göre en çok harcayan 5 uygulama.
struct MenuPanel: View {
    @ObservedObject var store: Store
    @AppStorage("menuMetric") private var metric = Metric.cpu
    @Environment(\.openWindow) private var openWindow
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled

    private var top: [AppUsage] {
        Array(store.snapshot.apps
            .filter { $0.isApp && metric.value($0) > 0 }
            .sorted { metric.value($0) > metric.value($1) }
            .prefix(5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Metric.allCases) { option in
                    Button { metric = option } label: {
                        VStack(spacing: 3) {
                            Image(systemName: option.icon).font(.system(size: 13))
                            Text(option.rawValue).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(metric == option ? .white : .secondary)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 9)
                            .fill(metric == option ? option.color : Color.primary.opacity(0.06)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 2) {
                if !store.ready {
                    ProgressView().controlSize(.small).frame(maxHeight: .infinity)
                } else if top.isEmpty {
                    Text("Şu anda kullanım yok").font(.system(size: 12))
                        .foregroundStyle(.secondary).frame(maxHeight: .infinity)
                } else {
                    let peak = top.first.map(metric.value) ?? 1
                    ForEach(top) { row($0, share: metric.value($0) / peak) }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 5 * 38 + 8)

            Divider()
            Toggle("Bilgisayar açılınca başlat", isOn: Binding(
                get: { startsAtLogin },
                set: { on in
                    try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                    startsAtLogin = SMAppService.mainApp.status == .enabled
                }))
                .toggleStyle(.switch).controlSize(.mini)
                .font(.system(size: 12))
            HStack {
                Button("Nabız'ı aç") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                if store.paused { Button("Devam et") { store.paused = false } }
                Button("Çıkış") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12, weight: .medium))
        }
        .padding(12)
        .frame(width: 320)
        .onAppear {
            store.refresh()
            startsAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func row(_ app: AppUsage, share: Double) -> some View {
        HStack(spacing: 9) {
            if let path = app.bundlePath {
                Image(nsImage: Icons.image(path)).resizable().frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(app.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer()
                    Text(metric.text(app)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                }
                GeometryReader { geometry in
                    Capsule().fill(metric.color)
                        .frame(width: max(3, geometry.size.width * min(share, 1)))
                }
                .frame(height: 3)
            }
        }
        .frame(height: 36)
        .contentShape(Rectangle())
        .contextMenu { TerminateMenu(app: app) }
    }
}
