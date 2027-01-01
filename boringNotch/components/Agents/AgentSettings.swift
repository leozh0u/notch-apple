// Notch Apple additions, 25 December 2026. GPL-3.0.
import AppKit
import Defaults
import SwiftUI

struct AgentSettings: View {
    @ObservedObject private var monitor = AgentMonitor.shared
    @Default(.agentPanel) private var agentPanel

    var body: some View {
        Form {
            Section {
                Defaults.Toggle("Show the Agents tab", key: .agentPanel)
                Defaults.Toggle("Show a cue in the closed notch when an agent waits for me", key: .agentCue)
                    .disabled(!agentPanel)
                LabeledContent("Status", value: !agentPanel ? "Off" : monitor.isListening ? "Listening" : "Could not open the local socket")
            } header: {
                Text("Agents")
            }
            Section {
                Button("Copy hooks for Claude Code") { copy(AgentHooks.claude) }
                Button("Copy hooks for Codex") { copy(AgentHooks.codex) }
            } header: {
                Text("Hooks")
            } footer: {
                Text("Add the copied text to ~/.claude/settings.json or ~/.codex/hooks.json yourself. Notch Apple never edits those files. The hooks tell this app a session's status, ID, subagent ID, project folder name, host app and process ID. They never send prompts, commands or files, and nothing leaves this Mac.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The settings text that makes each agent call `agent-hook`. Only the user adds it to their files.
enum AgentHooks {
    static var claude: String { json(agent: "claude", events: [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "PermissionRequest", "Elicitation", "Notification", "Stop", "StopFailure", "Interrupt", "SessionEnd",
    ]) }

    static var codex: String { json(agent: "codex", events: [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest", "Stop", "Interrupt", "SessionEnd",
    ]) }

    private static func json(agent: String, events: [String]) -> String {
        let path = Bundle.main.url(forResource: "agent-hook", withExtension: nil)?.path(percentEncoded: false) ?? "agent-hook"
        // The check keeps agents working after the app is moved or deleted.
        let command = "h='\(path.replacingOccurrences(of: "'", with: "'\\''"))'; [ ! -x \"$h\" ] || \"$h\" \(agent)"
        let settings = ["hooks": Dictionary(uniqueKeysWithValues: events.map { event in
            var hook: [String: Any] = ["type": "command", "command": command]
            // In the background, so the agent never waits. Both agents run these two in the foreground with their own short limit.
            if event != "SessionEnd" && event != "Interrupt" { hook["async"] = true }
            return (event, [["hooks": [hook]]])
        })]
        guard let data = try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
