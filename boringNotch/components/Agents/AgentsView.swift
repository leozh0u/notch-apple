// Notch Apple additions, 25 December 2026. GPL-3.0.
import Defaults
import SwiftUI

extension AgentSession.Status {
    var symbol: String {
        switch self {
        case .waiting: "hand.raised.fill"
        case .running: "circle.dotted"
        case .finished: "checkmark"
        }
    }

    var color: Color {
        switch self {
        case .waiting: .notchViolet
        case .running: .notchCyan
        case .finished: .gray
        }
    }

    var label: String {
        switch self {
        case .waiting: "Waiting for you"
        case .running: "Running"
        case .finished: "Finished"
        }
    }
}

struct AgentsView: View {
    @ObservedObject private var monitor = AgentMonitor.shared

    var body: some View {
        Group {
            if monitor.list.sessions.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.title3).foregroundStyle(Color.notchViolet)
                    Text("No agent sessions").foregroundStyle(.white)
                    Text("Claude Code and Codex appear here once their hooks are added in Settings.")
                        .font(.caption)
                        .foregroundStyle(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(monitor.list.sessions) { AgentRow(session: $0) }
                    }
                }
                .scrollIndicators(.automatic)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct AgentRow: View {
    let session: AgentSession
    @EnvironmentObject private var vm: BoringViewModel
    @State private var isHovering = false

    private var project: String { session.project.isEmpty ? "Untitled project" : session.project }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                AgentMonitor.shared.open(session)
                vm.close()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: session.status.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(session.status.color)
                        .frame(width: 18)
                    Text(project).foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
                    Text(session.agent.name).foregroundStyle(.gray).fixedSize()
                    Spacer(minLength: 8)
                    Text(session.status.label).foregroundStyle(session.status.color).fixedSize()
                    TimelineView(.everyMinute) { context in
                        Text(Self.age(from: session.since, to: context.date)).foregroundStyle(.gray).monospacedDigit()
                    }
                    .frame(width: 44, alignment: .trailing)
                }
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .disabled(session.app == nil)
            .help(session.app == nil ? "This session runs in the background and has no window" : "Bring \(project) to the front")
            .accessibilityLabel("\(project), \(session.agent.name), \(session.status.label)")

            Button { AgentMonitor.shared.dismiss(session) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).frame(width: 22, height: 26)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(.gray)
            .opacity(isHovering ? 1 : 0)
            .help("Hide until its next update")
            .accessibilityLabel("Hide \(project)")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .background(.white.opacity(isHovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
        .onHover { isHovering = $0 }
    }

    static func age(from start: Date, to end: Date) -> String {
        let minutes = Int(max(0, end.timeIntervalSince(start)) / 60)
        return minutes < 1 ? "now" : minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h"
    }
}

/// The closed notch shows this only while an agent needs an answer. It does not move.
struct AgentCue: View {
    let count: Int
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color.notchViolet.opacity(0.28))
            if count > 1 {
                Text("\(min(count, 9))").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            } else {
                Image(systemName: "hand.raised.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.notchViolet)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "One agent is waiting for you" : "\(count) agents are waiting for you")
    }
}
