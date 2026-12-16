import Foundation

/// Pure text helpers: titles, tags, links and search. No SwiftData, so they're easy to test.
enum ClipText {
    static let maxTitleLength = 80

    static func displayTitle(custom: String, content: String, kind: ClipKind) -> String {
        let trimmed = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        switch kind {
        case .link:
            if let url = normalizedURL(content), let host = url.host {
                let path = url.path == "/" ? "" : url.path
                return clamp(host.replacingOccurrences(of: "www.", with: "") + path)
            }
            return firstLine(content) ?? "Link"
        case .image:
            return firstLine(content) ?? "Image"
        case .text, .todo:
            return firstLine(content) ?? "Untitled"
        }
    }

    static func firstLine(_ text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let value = line.trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { return clamp(value) }
        }
        return nil
    }

    static func clamp(_ value: String) -> String {
        guard value.count > maxTitleLength else { return value }
        return String(value.prefix(maxTitleLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// "#Work, design  #work" -> ["work", "design"]
    static func parseTags(_ input: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",#"))
        for raw in input.components(separatedBy: separators) {
            let tag = raw.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            guard !tag.isEmpty, tag.count <= 32, !seen.contains(tag) else { continue }
            seen.insert(tag)
            result.append(tag)
        }
        return result
    }

    /// Accepts "example.com/x" as well as full URLs. Returns nil for plain prose.
    static func normalizedURL(_ text: String) -> URL? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(" "), !value.contains("\n") else { return nil }
        if let url = URL(string: value), let scheme = url.scheme?.lowercased(),
           ["http", "https"].contains(scheme), url.host != nil {
            return url
        }
        let looksLikeHost = value.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+(/.*)?$"#, options: .regularExpression) != nil
        if looksLikeHost, let url = URL(string: "https://" + value), url.host != nil { return url }
        return nil
    }

    /// Number of lines, ignoring blank lines at the start and end.
    static func lineCount(_ text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return trimmed.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
    }

    static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }

    /// Text shown under the title in a list row: what the title doesn't already say.
    /// Nil when the title already shows everything.
    static func preview(custom: String, content: String, kind: ClipKind) -> String? {
        let body = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        let hasCustomTitle = !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasCustomTitle || kind == .link { return body }
        var lines = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces).count <= maxTitleLength else {
            return body
        }
        lines.removeFirst()
        let rest = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? nil : rest
    }

    private static let secretWords = #"(?i)(password|passcode|passwd|api[ _-]?key|(^|[^a-z])key([^a-z]|$)|token|secret|private[ _-]?key|seed[ _-]?phrase|recovery[ _-]?codes?|\b2fa\b|\botp\b)"#

    /// True for text that is probably a password, key or token, so lists hide it.
    static func looksSecret(title: String, content: String, kind: ClipKind) -> Bool {
        guard kind == .text else { return false }
        if title.range(of: secretWords, options: .regularExpression) != nil { return true }
        return looksRandom(content)
    }

    /// One long token with no spaces that mixes letters and digits, like an API key or hash.
    static func looksRandom(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 20, value.count <= 512,
              !value.contains(where: { $0.isWhitespace }),
              normalizedURL(value) == nil else { return false }
        let letters = value.filter(\.isLetter).count
        let digits = value.filter(\.isNumber).count
        return letters >= 4 && digits >= 4
    }

    /// Title for a hidden clip whose title came from the secret itself: "80e2c5••••••".
    static func maskedTitle(_ title: String) -> String {
        String(title.prefix(6)) + "••••••"
    }

    static func looksLikeLink(_ text: String) -> Bool { normalizedURL(text) != nil }

    /// Case- and accent-insensitive match on every word of the query.
    static func matches(query: String, title: String, content: String, tags: [String], category: String?) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = ([title, content, category ?? ""] + tags + tags.map { "#" + $0 })
            .joined(separator: " ")
        return words.allSatisfy { word in
            haystack.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}
