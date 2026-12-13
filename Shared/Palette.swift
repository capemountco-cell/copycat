import SwiftUI

/// Copycat's colour rules.
/// White marks the one primary action and whatever is selected.
/// Amber means a reminder is scheduled. Yellow marks pinned clips. Green is the highlighter.
/// Red is only for deleting.
/// Everything else is two greys on black.
enum Palette {
    static let background = Color.black
    static let surface = Color(hex: 0x121214)
    static let raised = Color(hex: 0x1C1C1F)
    static let sheet = Color(hex: 0x0A0A0B)
    /// The darker well inside an open card.
    static let inset = Color(hex: 0x0E0E10)
    static let line = Color.white.opacity(0.08)
    static let text = Color(hex: 0xFAFAFA)
    static let body = Color(hex: 0xE4E4E7)
    static let muted = Color(hex: 0xA1A1AA)
    static let track = Color(hex: 0x2A2A2E)
    static let reminder = Color(hex: 0xF5B44A)
    static let pinned = Color(hex: 0xFACC15)
    /// Highlighter marker behind a title, with dark ink on top.
    static let highlight = Color(hex: 0x4ADE80)
    static let highlightInk = Color(hex: 0x052E16)
    /// Swipe action background: darker so its white label stays readable.
    static let highlightAction = Color(hex: 0x15803D)
    static let disabledText = Color(hex: 0x71717A)
    static let danger = Color(hex: 0xD93036)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
