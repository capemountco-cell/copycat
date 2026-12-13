import Foundation

/// The highlighter colours. None of them reuse yellow (pinned), amber (reminders) or red (delete).
enum HighlightColor: String, CaseIterable, Identifiable {
    case green, teal, blue, purple, pink, orange

    var id: String { rawValue }

    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// The outline and dot colour on a card.
    var hex: UInt32 {
        switch self {
        case .green: 0x4ADE80
        case .teal: 0x2DD4BF
        case .blue: 0x60A5FA
        case .purple: 0xA78BFA
        case .pink: 0xF472B6
        case .orange: 0xFB923C
        }
    }

    /// A darker shade for the swipe button, so its white label stays readable.
    var actionHex: UInt32 {
        switch self {
        case .green: 0x15803D
        case .teal: 0x0F766E
        case .blue: 0x2563EB
        case .purple: 0x7C3AED
        case .pink: 0xDB2777
        case .orange: 0xC2410C
        }
    }

    /// Unknown or missing values (older versions, other devices) fall back to green.
    init(stored: String?) {
        self = stored.flatMap(HighlightColor.init(rawValue:)) ?? .green
    }
}
