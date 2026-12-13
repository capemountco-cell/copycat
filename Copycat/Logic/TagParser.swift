import Foundation

enum TagParser {
    /// Splits free text like "work, #email  Urgent" into normalised tags: ["work", "email", "urgent"].
    static func parse(_ input: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",;").union(.whitespacesAndNewlines)
        var seen = Set<String>()
        var result: [String] = []
        for raw in input.components(separatedBy: separators) {
            let tag = normalize(raw)
            guard !tag.isEmpty, !seen.contains(tag) else { continue }
            seen.insert(tag)
            result.append(tag)
        }
        return result
    }

    /// Lowercases a tag, strips leading '#' and surrounding punctuation.
    static func normalize(_ raw: String) -> String {
        var tag = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while tag.hasPrefix("#") { tag.removeFirst() }
        tag = tag.trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "-_")))
        return String(tag.prefix(32))
    }

    /// Merges new tags into an existing list, keeping order and removing duplicates.
    static func merge(_ existing: [String], with new: [String]) -> [String] {
        var seen = Set<String>()
        return (existing + new).map(normalize).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
