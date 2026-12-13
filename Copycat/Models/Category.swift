import Foundation

/// Colour palette keys for categories. Concrete colours live in the design layer.
enum CategoryColor: String, Codable, CaseIterable, Identifiable {
    case blue, purple, orange, green, red, teal, pink, brown

    var id: String { rawValue }
}

struct Category: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var emoji: String
    var color: CategoryColor
    var createdAt: Date = Date()

    static let defaults: [Category] = [
        Category(name: "Email", emoji: "✉️", color: .blue),
        Category(name: "Meetings", emoji: "📅", color: .purple),
        Category(name: "Clients", emoji: "👥", color: .orange),
        Category(name: "Links", emoji: "🔗", color: .blue),
        Category(name: "Office", emoji: "🏢", color: .green),
        Category(name: "Personal", emoji: "⭐️", color: .orange),
    ]
}
