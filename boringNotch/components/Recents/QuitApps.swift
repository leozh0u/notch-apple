// Notch Apple additions, 25 December 2026. GPL-3.0.
import Foundation

struct QuitApp: Identifiable, Equatable {
    let id: String
    let name: String
    let url: URL
    let date: Date
}

/// The most recently quit apps, newest first. An app leaves the list when it opens again.
struct QuitAppList: Equatable {
    static let maximumCount = 5
    private(set) var apps: [QuitApp] = []

    mutating func quit(_ app: QuitApp) {
        apps.removeAll { $0.id == app.id }
        apps.insert(app, at: 0)
        if apps.count > Self.maximumCount { apps.removeLast(apps.count - Self.maximumCount) }
    }

    mutating func opened(_ id: QuitApp.ID) { apps.removeAll { $0.id == id } }
}
