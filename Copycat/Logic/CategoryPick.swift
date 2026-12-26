import Foundation

/// Rules for picking several categories for one clip.
enum CategoryPick {
    /// Reads the stored list; falls back to the single category older versions saved.
    static func ids(raw: String, legacy: UUID?) -> [UUID] {
        let parsed = raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
        var seen = Set<UUID>()
        let unique = parsed.filter { seen.insert($0).inserted }
        if unique.isEmpty, let legacy { return [legacy] }
        return unique
    }

    static func raw(_ ids: [UUID]) -> String {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }.map(\.uuidString).joined(separator: ",")
    }

    /// Tapping a chip adds it, or removes it if it was already picked.
    static func toggle(_ id: UUID, in ids: [UUID]) -> [UUID] {
        ids.contains(id) ? ids.filter { $0 != id } : ids + [id]
    }

    /// The filter on Clips: nothing picked shows everything, otherwise a clip in any picked category shows.
    static func shows(_ clipCategories: [UUID], filter: Set<UUID>) -> Bool {
        filter.isEmpty || clipCategories.contains(where: filter.contains)
    }

    /// What a row shows: "Email", "Email, Clients", or "Email +2" for three or more.
    static func label(_ names: [String]) -> String? {
        switch names.count {
        case 0: return nil
        case 1, 2: return names.joined(separator: ", ")
        default: return "\(names[0]) +\(names.count - 1)"
        }
    }

    /// Names to add for an install that has the older default list, skipping ones it already has.
    static func missing(_ wanted: [String], existing: [String]) -> [String] {
        let have = Set(existing.map { $0.lowercased() })
        return wanted.filter { !have.contains($0.lowercased()) }
    }
}
