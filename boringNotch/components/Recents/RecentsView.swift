// Notch Apple additions, 25 December 2026. GPL-3.0.
import Defaults
import SwiftUI

struct RecentsView: View {
    @Default(.reopenApps) private var reopenApps

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ClipboardColumn()
            if reopenApps {
                Rectangle().fill(.white.opacity(0.12)).frame(width: 0.5)
                QuitAppsColumn().frame(width: 172)
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .medium))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct ClipboardColumn: View {
    @ObservedObject private var monitor = RecentsMonitor.shared
    @Default(.clipboardHistory) private var recording

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text("Clipboard").foregroundStyle(.gray)
                Spacer()
                if !monitor.clipboard.entries.isEmpty {
                    Button("Clear all") { monitor.clearClipboard() }
                        .frame(height: 22)
                        .padding(.horizontal, 6)
                        .foregroundStyle(.gray)
                        .help("Forget everything in this list")
                }
                Button { recording.toggle() } label: {
                    Label(recording ? "Pause" : "Turn on", systemImage: recording ? "pause.fill" : "play.fill")
                        .frame(height: 22)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(recording ? Color.gray : Color.notchCyan)
                .help(recording ? "Stop recording what you copy" : "Record what you copy, in memory only")
            }
            if monitor.clipboard.entries.isEmpty {
                Text(recording ? "Copy something and it appears here." : "Off. Copies are kept in memory only, and password managers are skipped.")
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .multilineTextAlignment(.center)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(monitor.clipboard.entries) { ClipboardRow(entry: $0) }
                    }
                }
            }
        }
    }
}

private struct ClipboardRow: View {
    let entry: ClipboardEntry
    @State private var isHovering = false
    @State private var copied = false
    @State private var thumbnail: NSImage?

    var body: some View {
        HStack(spacing: 4) {
            Button {
                RecentsMonitor.shared.copy(entry)
            } label: {
                HStack(spacing: 8) {
                    icon.frame(width: 22, height: 22)
                    Text(title).foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .help("Copy again")
            .accessibilityLabel("Copy again: \(title)")

            Button { RecentsMonitor.shared.remove(entry) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).frame(width: 22, height: 26)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(.gray)
            .opacity(isHovering ? 1 : 0)
            .help("Remove from the list")
            .accessibilityLabel("Remove \(title)")
        }
        .padding(.horizontal, 6)
        .background(.white.opacity(isHovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
        .onHover { isHovering = $0 }
        .task(id: entry.id) {
            guard case .image(let data, _) = entry.content else { return }
            thumbnail = await Task.detached { Self.thumbnail(data) }.value
        }
    }

    @ViewBuilder private var icon: some View {
        switch entry.content {
        case .text: Image(systemName: "text.alignleft").foregroundStyle(.gray)
        case .link: Image(systemName: "link").foregroundStyle(Color.notchCyan)
        case .image:
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFill().frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Image(systemName: "photo").foregroundStyle(.gray)
            }
        }
    }

    private var title: String {
        switch entry.content {
        case .text(let text): String(text.prefix(200)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .link(let text): text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .image: "Image"
        }
    }

    /// Decodes a small version only, so a large screenshot does not stay unpacked in memory.
    private nonisolated static func thumbnail(_ data: Data) -> NSImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 88] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

private struct QuitAppsColumn: View {
    @ObservedObject private var monitor = RecentsMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recently quit").foregroundStyle(.gray).frame(height: 22)
            if monitor.quitApps.apps.isEmpty {
                Text("Apps you quit appear here.")
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(monitor.quitApps.apps) { QuitAppRow(app: $0) }
                    }
                }
            }
        }
    }
}

private struct QuitAppRow: View {
    let app: QuitApp
    @EnvironmentObject private var vm: BoringViewModel
    @State private var isHovering = false

    var body: some View {
        Button {
            RecentsMonitor.shared.reopen(app)
            vm.close()
        } label: {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path(percentEncoded: false)))
                    .resizable()
                    .frame(width: 20, height: 20)
                Text(app.name).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 28)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .background(.white.opacity(isHovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
        .onHover { isHovering = $0 }
        .help("Reopen \(app.name)")
        .accessibilityLabel("Reopen \(app.name)")
    }
}
