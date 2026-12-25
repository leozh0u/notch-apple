// Notch Apple additions, 25 December 2026. GPL-3.0.
import AppKit
import Defaults

@MainActor
final class AgentMonitor: ObservableObject {
    static let shared = AgentMonitor()

    @Published private(set) var list = AgentSessionList()
    /// False when the panel is on but the socket could not be opened.
    @Published private(set) var isListening = false

    private var listener: AgentListener?
    private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            for await enabled in Defaults.updates(.agentPanel) {
                guard let self else { return }
                if enabled { await self.listen() } else { self.stopListening() }
            }
        }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard let self else { return }
                if Defaults[.agentPanel], self.listener == nil { await self.listen() }
                self.prune()
            }
        }
    }

    private func listen() async {
        guard listener == nil, let handle = await XPCHelperClient.shared.openAgentSocket(),
              Defaults[.agentPanel], listener == nil else { return }
        listener = AgentListener(handle: handle) { event in
            Task { @MainActor in AgentMonitor.shared.list.apply(event) }
        }
        isListening = true
    }

    private func stopListening() {
        listener = nil
        isListening = false
        list = AgentSessionList()
    }

    private func prune() {
        var next = list
        next.prune { kill($0, 0) == 0 || errno != ESRCH }
        if next != list { list = next }
    }

    func dismiss(_ session: AgentSession) { list.remove(session.id) }

    /// Brings the app that hosts the session to the front. macOS offers no general way to pick one terminal tab.
    func open(_ session: AgentSession) {
        guard let id = session.app else { return }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first, app.activate(options: .activateAllWindows) {
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}
