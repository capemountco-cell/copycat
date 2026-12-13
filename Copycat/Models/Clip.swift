import Foundation

/// What kind of thing a clip holds.
enum ClipKind: String, Codable, CaseIterable, Identifiable {
    case text
    case link
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .text: return "Text"
        case .link: return "Link"
        case .image: return "Image"
        }
    }

    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .image: return "photo"
        }
    }
}

/// How often a reminder repeats.
enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case never
    case daily
    case weekly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .never: return "Once"
        case .daily: return "Every day"
        case .weekly: return "Every week"
        }
    }
}

/// A local reminder attached to a clip.
struct Reminder: Codable, Hashable {
    var date: Date
    var repeatRule: RepeatRule = .never

    /// The next time this reminder will fire on or after `now`, or nil if it has passed for good.
    func nextFireDate(after now: Date, calendar: Calendar = .current) -> Date? {
        if date >= now { return date }
        switch repeatRule {
        case .never:
            return nil
        case .daily, .weekly:
            let step: DateComponents = repeatRule == .daily ? DateComponents(day: 1) : DateComponents(day: 7)
            var candidate = date
            // Bounded loop: at most a few years of steps.
            for _ in 0..<2000 {
                guard let next = calendar.date(byAdding: step, to: candidate) else { return nil }
                candidate = next
                if candidate >= now { return candidate }
            }
            return nil
        }
    }
}

/// A saved snippet: text, link or image.
struct Clip: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var content: String
    var kind: ClipKind
    var imageFilename: String?
    var categoryID: UUID?
    var tags: [String] = []
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var lastCopiedAt: Date?
    var copyCount: Int = 0
    var reminder: Reminder?

    /// The most recent moment the clip was touched (created, edited or copied).
    var lastActivity: Date {
        max(updatedAt, lastCopiedAt ?? .distantPast)
    }

    /// The display title, falling back to the content when the title is blank.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return TitleSuggester.suggest(content: content, kind: kind)
    }
}
