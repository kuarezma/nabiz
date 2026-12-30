import AppKit
import SwiftUI

/// Sağ tık menüsü.
struct TerminateMenu: View {
    let app: AppUsage

    var body: some View {
        let isSelf = app.pids.contains(getpid())
        Button("Sonlandır…") { Terminator.confirm(app, force: false) }.disabled(isSelf)
        Button("Zorla Sonlandır…") { Terminator.confirm(app, force: true) }.disabled(isSelf)
        if let path = app.bundlePath {
            Divider()
            Button("Finder'da Göster") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
        }
    }
}

enum Terminator {
    /// Menü kapandıktan sonra onay penceresi açar.
    static func confirm(_ app: AppUsage, force: Bool) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "\(app.name) \(force ? "zorla sonlandırılsın" : "sonlandırılsın") mı?"
            alert.informativeText = force
                ? "\(app.count) işlem hemen kapatılır. Kaydedilmemiş veriler kaybolur."
                : "Uygulamadan kapanması istenir (\(app.count) işlem)."
            if let path = app.bundlePath { alert.icon = NSWorkspace.shared.icon(forFile: path) }
            let action = alert.addButton(withTitle: force ? "Zorla Sonlandır" : "Sonlandır")
            action.hasDestructiveAction = true
            action.keyEquivalent = ""
            alert.addButton(withTitle: "Vazgeç").keyEquivalent = "\r"
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }

            let denied = end(app, force: force)
            if denied > 0 {
                let error = NSAlert()
                error.messageText = "\(denied) işlem sonlandırılamadı"
                error.informativeText = "Bu işlemler sisteme ya da başka bir kullanıcıya ait."
                error.runModal()
            }
        }
    }

    /// İzin verilmediği için sinyal gönderilemeyen işlem sayısını döndürür.
    @discardableResult
    static func end(_ app: AppUsage, force: Bool) -> Int {
        // Nazik kapatmada uygulama kaydetme sorusunu gösterebilsin diye önce AppKit denenir.
        if !force, let bundle = app.bundlePath {
            let running = NSWorkspace.shared.runningApplications.filter {
                $0.bundleURL?.path == bundle && app.pids.contains($0.processIdentifier)
            }
            if !running.isEmpty, running.allSatisfy({ $0.terminate() }) { return 0 }
        }
        var denied = 0
        for pid in app.pids where pid > 1 && pid != getpid() {
            if kill(pid, force ? SIGKILL : SIGTERM) != 0, errno == EPERM { denied += 1 }
        }
        return denied
    }
}
