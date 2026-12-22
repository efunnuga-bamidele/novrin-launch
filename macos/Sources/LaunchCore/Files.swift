import CoreServices
import Foundation

/// One search at a time: macOS cannot stop one halfway, and a slow typist would pile them up.
private actor FileFinder {
    static let shared = FileFinder()
    func find(_ text: String) -> [Row] { Task.isCancelled ? [] : Files.find(text) }
}

/// Finds files by name with the index macOS already keeps. Nothing is read but names, places and dates.
public enum Files {
    @Sendable public static func search(_ text: String) async -> [Row] { await FileFinder.shared.find(text) }

    public static func find(_ text: String, limit: Int = 6) -> [Row] {
        let query = SearchName(text)
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init).filter { !$0.isEmpty }
        guard !words.isEmpty, query.joined.count >= 2 else { return [] }
        // Names with a word that starts this way first; anywhere in the name only when that finds little
        var hits = search(words.map { "kMDItemFSName == \"\(escaped($0))*\"cdw" }.joined(separator: " && "), query)
        if hits.count < limit { hits += search(words.map { "kMDItemFSName == \"*\(escaped($0))*\"cd" }.joined(separator: " && "), query) }
        var seen = Set<String>()
        return hits.sorted { ($0.score, $1.url.path) > ($1.score, $0.url.path) }.filter { seen.insert($0.url.path).inserted }.prefix(limit).map { Entry.file($0.url) }
    }

    static func escaped(_ word: String) -> String { word.reduce(into: "") { if "\\\"*?".contains($1) { $0 += "\\" }; $0.append($1) } }

    private struct Hit { let url: URL; let score: Double }

    private static func search(_ condition: String, _ query: SearchName) -> [Hit] {
        guard let q = MDQueryCreate(nil, condition as CFString, nil, nil) else { return [] }
        MDQuerySetSearchScope(q, [NSHomeDirectory()] as CFArray, 0)
        MDQuerySetMaxCount(q, 6000)         // many of the hits are in folders left out below
        guard MDQueryExecute(q, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        return (0..<MDQueryGetResultCount(q)).compactMap { i in
            guard let raw = MDQueryGetResultAtIndex(q, i) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, wanted(path) else { return nil }
            let url = URL(fileURLWithPath: path)
            let names = [SearchName(url.lastPathComponent), SearchName(url.deletingPathExtension().lastPathComponent)]
            let fit = names.compactMap { Match.score(query, $0) }.max() ?? 0.3
            let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date ?? .distantPast
            let recent = 0.2 * exp(-max(0, Date.now.timeIntervalSince(used)) / (30 * 86_400))
            return Hit(url: url, score: fit + recent)
        }
    }

    /// Leaves out what apps keep for themselves: the Library (but not iCloud Drive), hidden folders, the inside of apps and packages.
    static func wanted(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        guard path.hasPrefix(home + "/") else { return false }
        let parts = path.dropFirst(home.count + 1).split(separator: "/")
        if parts.first == "Library", parts.count < 2 || !["Mobile Documents", "CloudStorage"].contains(parts[1]) { return false }
        if path.lowercased().hasSuffix(".app") { return false }          // apps are found by the catalogue
        return !parts.contains { $0.hasPrefix(".") || $0 == "node_modules" } && !parts.dropLast().contains { p in packages.contains { p.lowercased().hasSuffix($0) } }
    }
    private static let packages = [".app", ".framework", ".bundle", ".xcodeproj", ".xcassets", ".photoslibrary", ".musiclibrary", ".tvlibrary", ".rtfd", ".pages", ".numbers", ".key"]
}
