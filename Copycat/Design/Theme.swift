import SwiftUI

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

/// Warm paper + olive palette taken from the reference designs.
enum Theme {
    static let background = Color(hex: 0xECE5D9)
    static let surface = Color(hex: 0xE0D9C8)
    static let surfaceRaised = Color(hex: 0xF4F0E7)
    static let border = Color(hex: 0xC9C0AE)
    static let divider = Color(hex: 0xCFC6B4)
    static let accent = Color(hex: 0x4D5A3D)
    static let accentPressed = Color(hex: 0x3D4830)
    static let onAccent = Color.white
    static let textPrimary = Color(hex: 0x2A2925)
    static let textSecondary = Color(hex: 0x6D685E)
    static let textTertiary = Color(hex: 0x948E82)
    static let danger = Color(hex: 0xB3402F)
    static let privacyTop = Color(hex: 0x24301F)
    static let privacyBottom = Color(hex: 0x182016)
    static let privacyText = Color(hex: 0xF3EEE2)

    static let cornerCard: CGFloat = 18
    static let cornerControl: CGFloat = 12
    static let pagePadding: CGFloat = 16

    static func titleFont(_ size: CGFloat = 32) -> Font { .system(size: size, weight: .bold, design: .serif) }
    static func headingFont(_ size: CGFloat = 20) -> Font { .system(size: size, weight: .semibold, design: .serif) }
}

extension CategoryColor {
    var color: Color {
        switch self {
        case .blue: return Color(hex: 0x3A5BD6)
        case .purple: return Color(hex: 0x7A3FD4)
        case .orange: return Color(hex: 0xD2652B)
        case .green: return Color(hex: 0x2F8F45)
        case .red: return Color(hex: 0xC8413A)
        case .teal: return Color(hex: 0x10808F)
        case .pink: return Color(hex: 0xC43A78)
        case .brown: return Color(hex: 0x8A5C33)
        }
    }

    /// Soft tinted fill used for category cards and badges.
    var fill: Color { color.opacity(0.12) }
    var stroke: Color { color.opacity(0.45) }

    var name: String { rawValue.capitalized }
}
