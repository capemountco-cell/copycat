import Foundation

/// Storage shared between the app and its widget.
enum AppGroup {
    static let identifier = "group.app.copycat.ios"

    /// Shared container when the App Group is available, otherwise the app's own Application Support.
    static var libraryDirectory: URL {
        if let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return shared
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
                .appendingPathComponent("Copycat", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Copycat", isDirectory: true)
    }

    static var imagesDirectory: URL {
        libraryDirectory.appendingPathComponent("Images", isDirectory: true)
    }

    static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}

/// Records copies made from the widget so the app can update "Recent" and copy counts.
enum WidgetCopyLog {
    static let pendingKey = "pendingWidgetCopies"
    static let lastKey = "lastWidgetCopy"

    struct Entry: Codable, Equatable {
        var clipID: UUID
        var date: Date
    }

    static func record(_ clipID: UUID, at date: Date = Date(), defaults: UserDefaults = AppGroup.defaults) {
        var pending = load(defaults: defaults)
        pending.append(Entry(clipID: clipID, date: date))
        if pending.count > 200 { pending.removeFirst(pending.count - 200) }
        if let data = try? JSONEncoder().encode(pending) { defaults.set(data, forKey: pendingKey) }
        if let data = try? JSONEncoder().encode(Entry(clipID: clipID, date: date)) { defaults.set(data, forKey: lastKey) }
    }

    static func load(defaults: UserDefaults = AppGroup.defaults) -> [Entry] {
        guard let data = defaults.data(forKey: pendingKey),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries
    }

    /// Returns and clears the pending copies.
    static func drain(defaults: UserDefaults = AppGroup.defaults) -> [Entry] {
        let entries = load(defaults: defaults)
        defaults.removeObject(forKey: pendingKey)
        return entries
    }

    static func last(defaults: UserDefaults = AppGroup.defaults) -> Entry? {
        guard let data = defaults.data(forKey: lastKey) else { return nil }
        return try? JSONDecoder().decode(Entry.self, from: data)
    }
}

/// A light, display-ready clip for the widget.
struct WidgetClip: Identifiable, Hashable {
    let id: UUID
    let title: String
    let subtitle: String
    let kind: ClipKind
    let isPinned: Bool
    let color: CategoryColor?
    let emoji: String?

    /// Pinned clips first, then most recently used.
    static func make(from snapshot: LibrarySnapshot, limit: Int) -> [WidgetClip] {
        let categories = Dictionary(uniqueKeysWithValues: snapshot.categories.map { ($0.id, $0) })
        return SearchEngine.sortDefault(snapshot.clips).prefix(max(0, limit)).map { clip in
            let category = clip.categoryID.flatMap { categories[$0] }
            let subtitle: String
            switch clip.kind {
            case .image: subtitle = clip.content.isEmpty ? "Image" : clip.content
            case .link, .text: subtitle = clip.content
            }
            return WidgetClip(
                id: clip.id,
                title: clip.displayTitle,
                subtitle: subtitle.replacingOccurrences(of: "\n", with: " "),
                kind: clip.kind,
                isPinned: clip.isPinned,
                color: category?.color,
                emoji: category?.emoji
            )
        }
    }
}
