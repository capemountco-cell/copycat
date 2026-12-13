import Foundation

/// The filter chips shown above lists.
enum ClipFilter: Hashable {
    case all
    case pinned
    case recent
    case reminders
    case kind(ClipKind)
    case category(UUID)
    case tag(String)
}

enum SearchEngine {
    /// How far back "Recent" reaches.
    static let recentWindow: TimeInterval = 7 * 24 * 60 * 60

    /// Filters and ranks clips for a query and filter. Pinned clips come first, then most recent activity.
    static func results(
        in clips: [Clip],
        query: String,
        filter: ClipFilter,
        categories: [Category],
        now: Date = Date()
    ) -> [Clip] {
        let categoryNames = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        let terms = tokens(query)

        let filtered = clips.filter { clip in
            guard matches(clip, filter: filter, now: now) else { return false }
            guard !terms.isEmpty else { return true }
            let haystack = searchableText(for: clip, categoryName: clip.categoryID.flatMap { categoryNames[$0] })
            return terms.allSatisfy { haystack.contains($0) }
        }

        switch filter {
        case .recent:
            return filtered.sorted { $0.lastActivity > $1.lastActivity }
        case .reminders:
            return filtered.sorted {
                ($0.reminder?.nextFireDate(after: now) ?? .distantFuture) < ($1.reminder?.nextFireDate(after: now) ?? .distantFuture)
            }
        default:
            return sortDefault(filtered)
        }
    }

    static func sortDefault(_ clips: [Clip]) -> [Clip] {
        clips.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.lastActivity > $1.lastActivity
        }
    }

    static func matches(_ clip: Clip, filter: ClipFilter, now: Date) -> Bool {
        switch filter {
        case .all: return true
        case .pinned: return clip.isPinned
        case .recent: return now.timeIntervalSince(clip.lastActivity) <= recentWindow
        case .reminders: return clip.reminder?.nextFireDate(after: now) != nil
        case .kind(let kind): return clip.kind == kind
        case .category(let id): return clip.categoryID == id
        case .tag(let tag): return clip.tags.contains(tag)
        }
    }

    static func tokens(_ query: String) -> [String] {
        fold(query).split(whereSeparator: { $0.isWhitespace }).map { token in
            var t = String(token)
            while t.hasPrefix("#") && t.count > 1 { t.removeFirst() }
            return t
        }
    }

    static func searchableText(for clip: Clip, categoryName: String?) -> String {
        var parts = [clip.title, clip.content, clip.kind.label]
        parts.append(contentsOf: clip.tags)
        if let categoryName { parts.append(categoryName) }
        return fold(parts.joined(separator: " "))
    }

    /// Case and diacritic insensitive folding.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}
