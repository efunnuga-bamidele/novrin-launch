import Foundation

/// A name prepared for matching, so each key press only compares.
public struct SearchName: Sendable, Equatable {
    let words: [String]
    /// The words with nothing between them: "wifi" finds "Wi-Fi".
    let joined: String
    let initials: String

    public init(_ name: String) {
        words = Match.words(name)
        joined = words.joined()
        initials = String(words.compactMap(\.first))
    }
}

public enum Match {
    /// Lower case, without accents or invisible marks (WhatsApp's name starts with one), cut at anything but letters and digits.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { $0.properties.generalCategory != .format }
            .reduce(into: String()) { $0.unicodeScalars.append($1) }
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// How well `query` fits, from 0 to 1, or nil when it does not.
    public static func score(_ query: SearchName, _ name: SearchName) -> Double? {
        let q = query.joined
        guard !q.isEmpty, !name.joined.isEmpty else { return nil }
        let share = min(Double(q.count) / Double(name.joined.count), 1)
        if q == name.joined { return 1 }
        if name.joined.hasPrefix(q) { return 0.88 + 0.08 * share }
        if query.words.allSatisfy({ part in name.words.contains { $0.hasPrefix(part) } }) { return 0.76 + 0.08 * share }
        if q.count >= 2, name.initials.hasPrefix(q) { return 0.74 }
        if q.count >= 2, name.joined.contains(q) { return 0.5 + 0.1 * share }
        // Letters left out: "phtshp". It must start where a word starts, and not be scattered over a long name
        if q.count >= 3, name.words.contains(where: { $0.first == q.first && isSubsequence(q, of: $0) }) { return 0.25 + 0.15 * share }
        return nil
    }

    private static func isSubsequence(_ q: String, of word: String) -> Bool {
        var rest = word[...]
        for c in q {
            guard let i = rest.firstIndex(of: c) else { return false }
            rest = rest[rest.index(after: i)...]
        }
        return q.count * 2 >= word.count
    }
}
