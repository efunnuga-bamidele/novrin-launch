import Foundation

/// What choosing a row does.
public enum Target: Equatable, Sendable {
    /// An app, a file or a folder.
    case item(URL)
    case settings(URL)
    case web(URL)
    case shortcut(String)
    case system(SystemCommand)
    case copy(String)
    /// Puts text in the search box, for an action that still needs its search words.
    case fill(String)
}

public enum SystemCommand: String, CaseIterable, Sendable {
    case screenSaver, displayOff, sleep
    var title: String { switch self { case .screenSaver: "Start Screen Saver"; case .displayOff: "Turn Off Display"; case .sleep: "Sleep" } }
    var symbol: String { switch self { case .screenSaver: "sparkles.tv"; case .displayOff: "display"; case .sleep: "moon.fill" } }
}

public enum RowImage: Equatable, Sendable { case file(String), symbol(String) }

public struct Row: Identifiable, Equatable, Sendable {
    public let id, title, detail: String
    public let picture: RowImage
    public let target: Target
    public init(id: String, title: String, detail: String, picture: RowImage, target: Target) {
        self.id = id
        self.title = title
        self.detail = detail
        self.picture = picture
        self.target = target
    }
    /// The file behind the row, to show in Finder.
    public var file: URL? { if case .item(let url) = target { url } else { nil } }
}

/// A row and the names it is found by.
public struct Entry: Sendable {
    public let row: Row
    let names: [SearchName]
    /// Words that also find it, but count for less than its name.
    let hints: [SearchName]
    init(_ row: Row, names: [String] = [], hints: [String] = []) {
        self.row = row
        self.names = ([row.title] + names).map(SearchName.init)
        self.hints = hints.map(SearchName.init)
    }

    func score(_ query: SearchName) -> Double? {
        let best = names.compactMap { Match.score(query, $0) }.max()
        let hint = hints.compactMap { Match.score(query, $0) }.max().map { $0 * 0.8 }
        return [best, hint].compactMap { $0 }.max()
    }

    static func file(_ url: URL) -> Row {
        Row(id: "item:" + url.path, title: url.lastPathComponent, detail: folder(of: url), picture: .file(url.path), target: .item(url))
    }

    /// "~/Documents/Bills"
    static func folder(of url: URL) -> String { (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath }
}
