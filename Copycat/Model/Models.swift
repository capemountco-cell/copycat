import Foundation
import SwiftData

enum ClipKind: String, Codable, CaseIterable, Identifiable {
    case text, link, image, todo
    var id: String { rawValue }

    var label: String {
        switch self {
        case .text: return "Text"
        case .link: return "Link"
        case .image: return "Image"
        case .todo: return "To-do"
        }
    }

    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .image: return "photo"
        case .todo: return "checklist"
        }
    }
}

/// Whether a clip's contents are hidden behind dots in lists.
enum Sensitivity: String, CaseIterable {
    case auto, hidden, shown
}

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case once, daily, weekly, monthly
    var id: String { rawValue }

    var label: String {
        switch self {
        case .once: return "Once"
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }
}

@Model
final class Clip {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    /// The text, the URL string, or (for images) the optional note.
    var content: String
    /// Empty means "use the first line of the content".
    var customTitle: String
    @Attribute(.externalStorage) var imageData: Data?
    /// The first category, kept for older versions and backups. Use `categoryIDs`.
    var categoryID: UUID?
    /// Every category the clip is in, as comma-separated UUIDs (empty = none).
    var categoryIDsRaw: String = ""
    var tags: [String]
    var pinned: Bool
    /// Marked with the highlighter (swipe right).
    var highlighted: Bool = false
    /// Which highlighter colour; see HighlightColor.
    var highlightColorRaw: String = "green"
    /// "auto" (hide if it looks like a password or key), "hidden" or "shown".
    var sensitivityRaw: String = "auto"
    var remindAt: Date?
    var repeatRaw: String
    var createdAt: Date
    var updatedAt: Date
    /// Soft delete, so Undo works and the deletion can sync.
    var deletedAt: Date?
    /// For a step of a to-do: the to-do it belongs to. Steps never show on Home.
    var parentID: UUID? = nil
    /// To-dos and steps: ticked off.
    var done: Bool = false
    /// Order of a step inside its to-do.
    var sortIndex: Int = 0

    init(
        id: UUID = UUID(),
        kind: ClipKind,
        content: String,
        customTitle: String = "",
        imageData: Data? = nil,
        categoryID: UUID? = nil,
        tags: [String] = [],
        pinned: Bool = false,
        remindAt: Date? = nil,
        repeatRule: RepeatRule = .once,
        createdAt: Date = .now,
        parentID: UUID? = nil,
        sortIndex: Int = 0
    ) {
        self.id = id
        self.kindRaw = kind.rawValue
        self.content = content
        self.customTitle = customTitle
        self.imageData = imageData
        self.categoryID = categoryID
        self.categoryIDsRaw = categoryID?.uuidString ?? ""
        self.tags = tags
        self.pinned = pinned
        self.remindAt = remindAt
        self.repeatRaw = repeatRule.rawValue
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.deletedAt = nil
        self.parentID = parentID
        self.done = false
        self.sortIndex = sortIndex
    }

    var isTodo: Bool { kind == .todo }

    /// All the clip's categories, in the order they were picked.
    var categoryIDs: [UUID] {
        get { CategoryPick.ids(raw: categoryIDsRaw, legacy: categoryID) }
        set {
            categoryIDsRaw = CategoryPick.raw(newValue)
            categoryID = newValue.first
        }
    }

    func isIn(_ category: UUID) -> Bool { categoryIDs.contains(category) }

    var kind: ClipKind {
        get { ClipKind(rawValue: kindRaw) ?? .text }
        set { kindRaw = newValue.rawValue }
    }

    var highlightColor: HighlightColor {
        get { HighlightColor(stored: highlightColorRaw) }
        set { highlightColorRaw = newValue.rawValue }
    }

    /// The colour shown on the card, or nil when the clip isn't highlighted.
    var highlight: HighlightColor? { highlighted ? highlightColor : nil }

    var repeatRule: RepeatRule {
        get { RepeatRule(rawValue: repeatRaw) ?? .once }
        set { repeatRaw = newValue.rawValue }
    }

    var title: String {
        ClipText.displayTitle(custom: customTitle, content: content, kind: kind)
    }

    var url: URL? {
        kind == .link ? ClipText.normalizedURL(content) : nil
    }

    var sensitivity: Sensitivity {
        get { Sensitivity(rawValue: sensitivityRaw) ?? .auto }
        set { sensitivityRaw = newValue.rawValue }
    }

    /// Contents hidden behind dots in lists, the peek and widgets.
    var isSecret: Bool {
        switch sensitivity {
        case .hidden: return true
        case .shown: return false
        case .auto: return ClipText.looksSecret(title: title, content: content, kind: kind)
        }
    }

    /// The title to show in lists: masked when the title is the secret itself.
    var listTitle: String {
        let custom = !customTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard isSecret, !custom, kind == .text else { return title }
        let titleIsWholeContent = title == content.trimmingCharacters(in: .whitespacesAndNewlines)
        if ClipText.looksRandom(title) || (sensitivity == .hidden && titleIsWholeContent) {
            return ClipText.maskedTitle(title)
        }
        return title
    }

    func touch() { updatedAt = .now }
}

@Model
final class ClipCategory {
    @Attribute(.unique) var id: UUID
    var name: String
    var symbol: String
    var sortOrder: Int
    var updatedAt: Date
    var deletedAt: Date?

    init(id: UUID = UUID(), name: String, symbol: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.sortOrder = sortOrder
        self.updatedAt = .now
        self.deletedAt = nil
    }

    static let symbols: [String] = [
        "folder", "envelope", "calendar", "person.2", "link", "building.2",
        "star", "briefcase", "banknote", "creditcard", "house", "airplane",
        "cart", "iphone", "lightbulb", "pencil", "music.note", "camera",
        "key", "heart", "graduationcap", "fork.knife", "car", "doc.text",
        "square.grid.2x2", "globe", "paintpalette"
    ]

    static let defaults: [(String, String)] = [
        ("Email", "envelope"), ("Meetings", "calendar"), ("Clients", "person.2"),
        ("Links", "link"), ("Office", "building.2"), ("Personal", "star"),
        ("Apps", "square.grid.2x2"), ("Domains", "globe"), ("Brand", "paintpalette")
    ]

    /// Added in a later version; existing installs get these once.
    static let addedLater: [(key: String, items: [(String, String)])] = [
        (key: "seeded.categories.v2", items: [("Apps", "square.grid.2x2"), ("Domains", "globe")]),
        (key: "seeded.categories.v3", items: [("Brand", "paintpalette")])
    ]
}
