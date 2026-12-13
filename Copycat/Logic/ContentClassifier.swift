import Foundation

enum ContentClassifier {
    /// Returns `.link` when the text is a single web address, otherwise `.text`.
    static func kind(for text: String) -> ClipKind {
        url(from: text) != nil ? .link : .text
    }

    /// Parses text that is entirely one URL (with or without a scheme) into a URL.
    static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }) else { return nil }

        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() {
            if ["http", "https"].contains(scheme), let host = url.host, host.contains(".") {
                return url
            }
            if ["mailto", "tel", "sms", "facetime"].contains(scheme) {
                return url
            }
            return nil
        }

        // Bare domain like "example.com/path" or "www.example.com".
        let pattern = #"^(www\.)?[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(:[0-9]+)?(/\S*)?$"#
        if trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil,
           !trimmed.contains("@"),
           let url = URL(string: "https://" + trimmed) {
            return url
        }
        return nil
    }
}

enum TitleSuggester {
    /// Suggests a short title for a clip from its content.
    static func suggest(content: String, kind: ClipKind) -> String {
        switch kind {
        case .image:
            let first = firstLine(of: content)
            return first.isEmpty ? "Image" : truncate(first)
        case .link:
            if let url = ContentClassifier.url(from: content) {
                if let host = url.host {
                    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                }
                return truncate(url.absoluteString)
            }
            fallthrough
        case .text:
            let first = firstLine(of: content)
            return first.isEmpty ? "Untitled" : truncate(first)
        }
    }

    static func firstLine(of text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { !$0.isEmpty }) ?? ""
    }

    static func truncate(_ text: String, limit: Int = 40) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
