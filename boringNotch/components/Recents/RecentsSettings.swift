// Notch Apple additions, 25 December 2026. GPL-3.0.
import Defaults
import SwiftUI

struct RecentsSettings: View {
    var body: some View {
        Form {
            Section {
                Defaults.Toggle("Show the Recents tab", key: .recentsPanel)
                Defaults.Toggle("Offer recently quit apps", key: .reopenApps)
            } header: {
                Text("Recents")
            }
            Section {
                Defaults.Toggle("Record what I copy", key: .clipboardHistory)
                Button("Clear clipboard history") { RecentsMonitor.shared.clearClipboard() }
            } header: {
                Text("Clipboard history")
            } footer: {
                Text("Keeps the last \(ClipboardHistory.maximumCount) copied texts, links and images in memory until you quit. Nothing is saved to disk. Items that password managers mark as private are skipped, and so are files.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
