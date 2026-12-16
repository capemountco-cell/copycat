import Foundation

/// Pure rules for to-dos: splitting a brain dump without AI, and when a to-do is over.
enum TodoLogic {
    /// How finely "Break it down" splits a to-do.
    enum Detail: String, CaseIterable, Identifiable {
        case few, normal, many
        var id: String { rawValue }
        var label: String {
            switch self {
            case .few: return "Fewer"
            case .normal: return "Normal"
            case .many: return "Tiny steps"
            }
        }
    }

    /// Splits a brain dump into separate to-dos without AI: one per line, list item,
    /// sentence or semicolon/comma-separated part. Bullets and numbers are removed,
    /// duplicates dropped, and the first letter capitalised.
    static func splitBrainDump(_ text: String) -> [String] {
        var pieces: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let line = stripBullet(String(line))
            for sentence in line.components(separatedBy: CharacterSet(charactersIn: ";")) {
                let parts = splitSentences(sentence)
                for part in parts {
                    let commaParts = part.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    // Only split on commas when every part looks like its own task (two words or more).
                    if commaParts.count > 1, commaParts.allSatisfy({ $0.split(separator: " ").count >= 2 }) {
                        pieces.append(contentsOf: commaParts)
                    } else {
                        pieces.append(part)
                    }
                }
            }
        }
        var seen = Set<String>()
        var result: [String] = []
        for piece in pieces {
            var item = stripBullet(piece).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
            guard !item.isEmpty else { continue }
            item = item.prefix(1).uppercased() + item.dropFirst()
            let key = item.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(item)
        }
        return Array(result.prefix(40))
    }

    private static func stripBullet(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"^(\[[ xX]?\]|[-*•·–—]|\d{1,2}[.)])\s*"#, with: "", options: .regularExpression)
    }

    private static func splitSentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"([.!?])\s+(?=[A-Z])"#, with: "$1\n", options: .regularExpression)
            .split(separator: "\n").map(String.init)
    }

    /// A to-do whose one-off reminder time has passed is finished: it gets removed.
    /// Repeating reminders and to-dos with no reminder stay until ticked off.
    static func isExpired(remindAt: Date?, rule: RepeatRule, now: Date) -> Bool {
        guard rule == .once, let remindAt else { return false }
        return remindAt <= now
    }

    /// "2 of 5 steps", or nil when there are no steps.
    static func progress(done: Int, total: Int) -> String? {
        guard total > 0 else { return nil }
        return done == total ? "All \(total) steps done" : "\(done) of \(total) steps"
    }
}
