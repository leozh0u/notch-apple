// Notch Apple additions, 25 December 2026. GPL-3.0.
import Foundation

/// One line of JSON sent by the bundled agent-hook. It carries status and names only, never prompts,
/// commands or file contents.
struct AgentEvent: Decodable, Equatable {
    enum Kind: String, Decodable {
        case started, running, waiting, finished, ended
        /// Someone in the session still waits, but the agent does not say who.
        case reminder
    }

    let agent: AgentSession.Agent
    let session: String
    let kind: Kind
    let time: TimeInterval
    var project = ""
    var app: String?
    var pid: Int32?
    /// The subagent inside the session that caused the event, if it was not the main agent.
    var subagent: String?

    static let maximumLength = 4_096

    private enum CodingKeys: String, CodingKey { case agent, session, kind, time, project, app, pid, subagent }

    init(agent: AgentSession.Agent, session: String, kind: Kind, time: TimeInterval, project: String = "",
         app: String? = nil, pid: Int32? = nil, subagent: String? = nil) {
        (self.agent, self.session, self.kind, self.time) = (agent, session, kind, time)
        (self.project, self.app, self.pid, self.subagent) = (project, app, pid, subagent)
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        agent = try values.decode(AgentSession.Agent.self, forKey: .agent)
        session = try values.decode(String.self, forKey: .session)
        kind = try values.decode(Kind.self, forKey: .kind)
        time = try values.decode(TimeInterval.self, forKey: .time)
        project = try values.decodeIfPresent(String.self, forKey: .project) ?? ""
        app = try values.decodeIfPresent(String.self, forKey: .app)
        pid = try values.decodeIfPresent(Int32.self, forKey: .pid)
        subagent = try values.decodeIfPresent(String.self, forKey: .subagent)
    }

    init?(line: Data) {
        guard line.count <= Self.maximumLength, let event = try? JSONDecoder().decode(Self.self, from: line),
              !event.session.isEmpty, event.session.count <= 200 else { return nil }
        self = event
        project = String(project.filter { !$0.isNewline }.prefix(80))
    }
}

struct AgentSession: Identifiable, Equatable {
    enum Agent: String, Decodable { case claude, codex
        var name: String { self == .claude ? "Claude Code" : "Codex" }
    }
    enum Status: Int { case waiting, running, finished }

    let agent: Agent
    let session: String
    var project: String
    var status: Status
    var app: String?
    var pid: Int32?
    /// When the current status began.
    var since: Date
    var lastEvent: TimeInterval
    /// Who waits for the user: subagent ids, or an empty string for the main agent. Empty after a reminder.
    var waiters: Set<String> = []

    var id: String { "\(agent.rawValue):\(session)" }
}

struct AgentSessionList: Equatable {
    static let maximumCount = 24
    static let finishedLifetime: TimeInterval = 6 * 3_600
    /// A long tool call sends nothing until it ends, so this is generous. Dead processes go sooner.
    static let silentLifetime: TimeInterval = 12 * 3_600

    private(set) var sessions: [AgentSession] = []
    /// Remembers ended sessions, because a hook that ran late could otherwise bring one back.
    private var ended: [String: TimeInterval] = [:]

    var waiting: [AgentSession] { sessions.filter { $0.status == .waiting } }
    var runningCount: Int { sessions.count { $0.status == .running } }

    mutating func apply(_ event: AgentEvent, now: Date = .now) {
        let id = "\(event.agent.rawValue):\(event.session)"
        // Nothing legitimate comes from the future; clamping stops one bad clock from freezing a row.
        let time = min(event.time, now.timeIntervalSince1970)
        let index = sessions.firstIndex { $0.id == id }

        if event.kind == .ended {
            guard event.subagent == nil else { return }
            ended[id] = time
            if let index { sessions.remove(at: index) }
            return
        }
        if let end = ended[id] {
            guard time > end else { return }
            ended[id] = nil
        }

        // An agent sends this beside its first prompt, in either order, and again when it compacts
        // mid-turn. So it adds a session but never changes one, and never outranks a real status.
        if event.kind == .started {
            guard index == nil, event.subagent == nil else { return }
            sessions.append(AgentSession(agent: event.agent, session: event.session, project: event.project,
                                         status: .finished, app: event.app, pid: event.pid, since: now, lastEvent: time - 5))
            sort()
            return
        }

        let status: AgentSession.Status = switch event.kind {
        case .waiting, .reminder: .waiting
        case .running: .running
        default: .finished
        }
        guard let index else {
            guard event.subagent == nil || status == .waiting else { return }
            sessions.append(AgentSession(agent: event.agent, session: event.session, project: event.project,
                                         status: status, app: event.app, pid: event.pid, since: now, lastEvent: time,
                                         waiters: event.kind == .waiting ? [event.subagent ?? ""] : []))
            sort()
            return
        }
        // Hooks run side by side, so a slower one can arrive after a newer one.
        guard time >= sessions[index].lastEvent else { return }
        sessions[index].lastEvent = time
        if !event.project.isEmpty { sessions[index].project = event.project }
        if let app = event.app { sessions[index].app = app }
        if let pid = event.pid { sessions[index].pid = pid }
        // A subagent can ask a question or get its answer, but it does not start or finish the session.
        if event.subagent != nil && (status == .finished || status == .running && sessions[index].status != .waiting) { return }
        switch event.kind {
        case .waiting: sessions[index].waiters.insert(event.subagent ?? "")
        case .running where !sessions[index].waiters.isEmpty:
            // Only the agent that asked can show that its question was answered.
            sessions[index].waiters.remove(event.subagent ?? "")
            guard sessions[index].waiters.isEmpty else { return }
        case .finished: sessions[index].waiters = []
        default: break
        }
        if sessions[index].status != status {
            sessions[index].status = status
            sessions[index].since = now
        }
        sort()
    }

    mutating func remove(_ id: AgentSession.ID) {
        sessions.removeAll { $0.id == id }
    }

    mutating func prune(now: Date = .now, isAlive: (Int32) -> Bool) {
        let seconds = now.timeIntervalSince1970
        sessions.removeAll { session in
            if let pid = session.pid, !isAlive(pid) { return true }
            let limit = session.status == .finished ? Self.finishedLifetime : Self.silentLifetime
            return seconds - session.lastEvent > limit
        }
        ended = ended.filter { seconds - $0.value < 3_600 }
    }

    private mutating func sort() {
        sessions.sort {
            $0.status == $1.status ? $0.since > $1.since : $0.status.rawValue < $1.status.rawValue
        }
        if sessions.count > Self.maximumCount { sessions.removeLast(sessions.count - Self.maximumCount) }
    }
}
