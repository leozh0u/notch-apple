import Foundation

@main struct AgentSessionChecks {
    static func main() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        func event(_ kind: AgentEvent.Kind, _ seconds: Double, session: String = "a", subagent: String? = nil,
                   pid: Int32? = nil) -> AgentEvent {
            AgentEvent(agent: .claude, session: session, kind: kind, time: at(seconds).timeIntervalSince1970,
                       project: "demo", pid: pid, subagent: subagent)
        }
        var list = AgentSessionList()

        list.apply(event(.running, 0), now: at(0))
        precondition(list.sessions.count == 1 && list.runningCount == 1 && list.waiting.isEmpty)
        list.apply(event(.waiting, 5), now: at(5))
        precondition(list.waiting.count == 1 && list.sessions[0].since == at(5))
        list.apply(event(.running, 4), now: at(6))
        precondition(list.waiting.count == 1, "A late, older hook must not hide a request")
        list.apply(event(.running, 9), now: at(9))
        precondition(list.runningCount == 1, "An answered request goes back to running")
        list.apply(event(.finished, 12), now: at(12))
        list.apply(event(.running, 11), now: at(13))
        precondition(list.sessions[0].status == .finished, "A slow tool hook must not restart a finished turn")

        list.apply(event(.running, 14, subagent: "x"), now: at(14))
        precondition(list.sessions[0].status == .finished, "A subagent must not restart its session")
        list.apply(event(.waiting, 15, subagent: "x"), now: at(15))
        precondition(list.waiting.count == 1, "A subagent's request still needs an answer")
        list.apply(event(.finished, 16, subagent: "x"), now: at(16))
        precondition(list.waiting.count == 1)
        list.apply(event(.running, 17, subagent: "x"), now: at(17))
        precondition(list.runningCount == 1)

        list.apply(event(.ended, 20), now: at(20))
        list.apply(event(.running, 19), now: at(21))
        precondition(list.sessions.isEmpty, "A late hook must not bring back an ended session")
        list.apply(event(.running, 30), now: at(30))
        precondition(list.sessions.count == 1, "A resumed session comes back")
        list.apply(event(.finished, 99_999), now: at(31))
        list.apply(event(.running, 32), now: at(32))
        precondition(list.runningCount == 1, "A wrong clock must not freeze a session")

        list.apply(event(.finished, 40, session: "b"), now: at(40))
        list.apply(event(.waiting, 41, session: "c"), now: at(41))
        precondition(list.sessions.map(\.session) == ["c", "a", "b"], "Waiting first, then running, then finished")
        list.apply(event(.running, 42, session: "dead", pid: 7), now: at(42))
        list.prune(now: at(43)) { $0 != 7 }
        precondition(!list.sessions.contains { $0.session == "dead" }, "A dead process leaves the list")
        list.prune(now: at(40 + AgentSessionList.finishedLifetime + 1)) { _ in true }
        precondition(list.sessions.map(\.session) == ["c", "a"], "Old finished sessions leave first")
        for index in 0..<60 { list.apply(event(.finished, 50, session: "s\(index)"), now: at(50)) }
        precondition(list.sessions.count == AgentSessionList.maximumCount && list.sessions[0].session == "c")

        var starts = AgentSessionList()
        starts.apply(event(.started, 1.001, session: "s"), now: at(2))
        precondition(starts.sessions.map(\.status) == [.finished])
        starts.apply(event(.running, 1, session: "s"), now: at(2))
        precondition(starts.runningCount == 1, "A prompt sent beside the start must win, in either order")
        starts.apply(event(.started, 3, session: "s"), now: at(3))
        precondition(starts.runningCount == 1, "Compacting mid-turn must not finish the turn")

        var shared = AgentSessionList()
        shared.apply(event(.running, 1), now: at(1))
        shared.apply(event(.waiting, 2, subagent: "x"), now: at(2))
        shared.apply(event(.running, 3), now: at(3))
        shared.apply(event(.running, 4, subagent: "y"), now: at(4))
        precondition(shared.waiting.count == 1, "Other agents at work must not hide a request")
        shared.apply(event(.reminder, 5), now: at(5))
        shared.apply(event(.waiting, 6), now: at(6))
        shared.apply(event(.running, 7, subagent: "x"), now: at(7))
        precondition(shared.waiting.count == 1, "The main agent still waits")
        shared.apply(event(.running, 8), now: at(8))
        precondition(shared.runningCount == 1, "Both answered")
        shared.apply(event(.reminder, 9), now: at(9))
        precondition(shared.waiting.count == 1)
        shared.apply(event(.running, 10, subagent: "x"), now: at(10))
        precondition(shared.runningCount == 1, "After a reminder alone, any sign of work clears it")
        shared.apply(event(.waiting, 11, subagent: "x"), now: at(11))
        shared.apply(event(.finished, 12), now: at(12))
        shared.apply(event(.waiting, 13), now: at(13))
        shared.apply(event(.running, 14), now: at(14))
        precondition(shared.runningCount == 1, "A finished turn forgets who waited")

        let line = #"{"agent":"codex","session":"x","kind":"waiting","time":5,"project":"one\ntwo","app":"com.example","pid":12}"#
        let parsed = AgentEvent(line: Data(line.utf8))
        precondition(parsed?.agent == .codex && parsed?.project == "onetwo" && parsed?.pid == 12 && parsed?.subagent == nil)
        for bad in ["", "{}", "nonsense", #"{"agent":"other","session":"x","kind":"waiting","time":5}"#,
                    #"{"agent":"codex","session":"","kind":"waiting","time":5}"#,
                    #"{"agent":"codex","session":"x","kind":"waiting","time":5,"project":""# + String(repeating: "x", count: 5_000) + "\"}"] {
            precondition(AgentEvent(line: Data(bad.utf8)) == nil, "Bad input must be ignored")
        }
        print("Agent session checks passed")
    }
}
