// Notch Apple additions, 25 December 2026. GPL-3.0.
import AppKit
import Combine
import Defaults

@MainActor
final class RecentsMonitor: ObservableObject {
    static let shared = RecentsMonitor()

    @Published private(set) var clipboard = ClipboardHistory()
    @Published private(set) var quitApps = QuitAppList()

    private let pasteboard = NSPasteboard.general
    private var changeCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var observers: Set<AnyCancellable> = []

    func start() {
        guard observers.isEmpty else { return }
        // Record only while the tab that shows the copies is on.
        Defaults.publisher(keys: .clipboardHistory, .recentsPanel).sink {
            Task { @MainActor in RecentsMonitor.shared.setRecording(Defaults[.clipboardHistory] && Defaults[.recentsPanel]) }
        }.store(in: &observers)

        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.didTerminateApplicationNotification).sink { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in RecentsMonitor.shared.didQuit(app) }
        }.store(in: &observers)
        center.publisher(for: NSWorkspace.didLaunchApplicationNotification).sink { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in
                if let id = app?.bundleIdentifier { RecentsMonitor.shared.quitApps.opened(id) }
            }
        }.store(in: &observers)
    }

    // MARK: Clipboard

    private func setRecording(_ recording: Bool) {
        timer?.invalidate()
        timer = nil
        // Whatever was copied while paused stays out.
        changeCount = pasteboard.changeCount
        guard recording else { return }
        // macOS has no notification for copies. Comparing one number is cheap.
        let timer = Timer(timeInterval: 0.6, repeats: true) { _ in
            Task { @MainActor in RecentsMonitor.shared.checkPasteboard() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func checkPasteboard() {
        guard timer != nil, pasteboard.changeCount != changeCount else { return }
        let count = pasteboard.changeCount
        changeCount = count
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        Task {
            // An app can write the text first and its "private" marker just after, under the same count.
            try? await Task.sleep(for: .milliseconds(150))
            guard timer != nil, changeCount == count, pasteboard.changeCount == count,
                  let content = ClipboardReader.content(of: pasteboard, frontmostApp: app) else { return }
            clipboard.add(content)
        }
    }

    func copy(_ entry: ClipboardEntry) {
        ClipboardReader.write(entry, to: pasteboard)
        changeCount = pasteboard.changeCount
        clipboard.add(entry.content)
    }

    func remove(_ entry: ClipboardEntry) { clipboard.remove(entry.id) }
    func clearClipboard() { clipboard.clear() }

    // MARK: Quit apps

    private func didQuit(_ app: NSRunningApplication?) {
        guard Defaults[.reopenApps], let app, app.activationPolicy == .regular,
              let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier, let url = app.bundleURL else { return }
        quitApps.quit(QuitApp(id: id, name: app.localizedName ?? url.deletingPathExtension().lastPathComponent, url: url, date: .now))
    }

    func reopen(_ app: QuitApp) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: configuration)
    }
}
