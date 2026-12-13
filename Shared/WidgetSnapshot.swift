import Foundation

/// What the app shares with its widgets: a small JSON file in the app group.
/// If the app group isn't available (some sideload setups), both sides fall back
/// to their own storage and the widget shows its empty state.
struct WidgetClip: Codable, Hashable, Identifiable {
    var id: UUID
    var title: String
    var reminder: String?
}

struct WidgetSnapshot: Codable, Equatable {
    var recent: [WidgetClip]
    var pinned: WidgetClip?
    var updatedAt: Date

    static let empty = WidgetSnapshot(recent: [], pinned: nil, updatedAt: .distantPast)
}

enum SharedContainer {
    static let appGroup = "group.com.capemountco.copycat"
    static let widgetKind = "CopycatWidget"

    private static var fileURL: URL? {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        return base?.appendingPathComponent("widget-snapshot.json")
    }

    static func write(_ snapshot: WidgetSnapshot) {
        guard let url = fileURL, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func read() -> WidgetSnapshot {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }
}

/// Deep links the widgets (and notifications) use to drive the app.
enum DeepLink: Equatable {
    case newClip
    case saveClipboard
    case open(UUID)
    case copy(UUID)

    var url: URL {
        switch self {
        case .newClip: return URL(string: "copycat://new")!
        case .saveClipboard: return URL(string: "copycat://paste")!
        case .open(let id): return URL(string: "copycat://clip/\(id.uuidString)")!
        case .copy(let id): return URL(string: "copycat://copy/\(id.uuidString)")!
        }
    }

    init?(url: URL) {
        guard url.scheme == "copycat", let host = url.host else { return nil }
        let id = url.pathComponents.dropFirst().first.flatMap(UUID.init(uuidString:))
        switch host {
        case "new": self = .newClip
        case "paste": self = .saveClipboard
        case "clip": guard let id else { return nil }; self = .open(id)
        case "copy": guard let id else { return nil }; self = .copy(id)
        default: return nil
        }
    }
}
