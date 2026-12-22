import Foundation
import NovrinKit

public enum SearchEngine: String, Codable, CaseIterable, Sendable {
    case duckDuckGo, google, bing, ecosia
    public var title: String { switch self { case .duckDuckGo: "DuckDuckGo"; case .google: "Google"; case .bing: "Bing"; case .ecosia: "Ecosia" } }
    var address: String {
        switch self {
        case .duckDuckGo: "https://duckduckgo.com/?q={query}"
        case .google: "https://www.google.com/search?q={query}"
        case .bing: "https://www.bing.com/search?q={query}"
        case .ecosia: "https://www.ecosia.org/search?q={query}"
        }
    }
}

public struct LaunchSettings: Codable, Equatable, Sendable {
    /// ⌥Space
    public var shortcut = LaunchSettings.shortcuts[0]
    /// Tried in turn on the first start, since other assistants also like ⌥Space: then ⌃⌥Space and ⌥⌘L.
    public static let shortcuts = [KeyCombo(keyCode: 49, option: true), KeyCombo(keyCode: 49, option: true, control: true), KeyCombo(keyCode: 37, command: true, option: true)]
    public var findFiles = true
    public var learn = true
    public var engine = SearchEngine.duckDuckGo
    public init() {}

    /// A file from an older or newer version keeps every setting it has.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .shortcut) ?? shortcut
        findFiles = try c.decodeIfPresent(Bool.self, forKey: .findFiles) ?? findFiles
        learn = try c.decodeIfPresent(Bool.self, forKey: .learn) ?? learn
        engine = (try? c.decodeIfPresent(SearchEngine.self, forKey: .engine)) ?? engine
    }
}

/// Something the user added: a word that opens a page, an item or an Apple Shortcut.
public struct QuickAction: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case web, item, shortcut }
    public var id = UUID()
    public var name, keyword: String
    public var kind: Kind
    /// The address, the path or the shortcut's name.
    public var value: String

    public init(name: String = "", keyword: String = "", kind: Kind = .web, value: String = "") {
        self.name = name
        self.keyword = keyword
        self.kind = kind
        self.value = value
    }

    static let placeholder = "{query}"
    public var takesWords: Bool { kind == .web && value.contains(Self.placeholder) }

    /// What is wrong with it, or nil.
    public func problem(among others: [QuickAction]) -> String? {
        let key = keyword.trimmingCharacters(in: .whitespaces)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Give it a name." }
        if key.contains(where: \.isWhitespace) { return "The keyword must be one word." }
        if takesWords, key.isEmpty { return "An address with {query} needs a keyword." }
        if !key.isEmpty, others.contains(where: { $0.id != id && $0.keyword.lowercased() == key.lowercased() }) { return "“\(key)” is already used by another action." }
        switch kind {
        case .web: if address(for: "test") == nil { return "That is not a web address." }
        case .item: if value.isEmpty { return "Choose a file, a folder or an app." }
        case .shortcut: if value.trimmingCharacters(in: .whitespaces).isEmpty { return "Type the shortcut’s name." }
        }
        return nil
    }

    func address(for words: String) -> URL? { WebAddress.fill(value, with: words) }

    public var picture: RowImage { row.picture }
    var row: Row { row(words: "") }
    func row(words: String) -> Row {
        let target: Target, picture: RowImage
        switch kind {
        case .web:
            picture = .symbol("globe")
            if takesWords, words.isEmpty { target = .fill(keyword + " ") } else if let url = address(for: words) { target = .web(url) } else { target = .fill(keyword) }
        case .item: (target, picture) = (.item(URL(fileURLWithPath: value)), .file(value))
        case .shortcut: (target, picture) = (.shortcut(value), .symbol("square.2.layers.3d.fill"))
        }
        let detail = keyword.isEmpty ? "Quick action" : takesWords ? "Quick action · \(keyword) and what to look for" : "Quick action · \(keyword)"
        return Row(id: "action:" + id.uuidString, title: words.isEmpty ? name : "\(name): \(words)", detail: detail, picture: picture, target: target)
    }

    public static let examples = [
        QuickAction(name: "YouTube", keyword: "yt", value: "https://www.youtube.com/results?search_query={query}"),
        QuickAction(name: "Wikipedia", keyword: "wiki", value: "https://en.wikipedia.org/w/index.php?search={query}"),
        QuickAction(name: "Maps", keyword: "map", value: "https://maps.apple.com/?q={query}"),
    ]
}

public enum WebAddress {
    /// Only letters, digits and - . _ ~ pass as they are, so words can never change the rest of the address.
    static func fill(_ address: String, with words: String) -> URL? {
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let encoded = words.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        var text = address.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: QuickAction.placeholder, with: encoded)
        let bare = !text.contains(":") || text.firstMatch(of: /^[A-Za-z0-9.-]+\.[A-Za-z]{2,}(:\d+)?(\/|$)/) != nil
        if bare { text = "https://" + text }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "http" || scheme == "https" { 
            // A name on the home network, http://nas, has no dot, but it must be typed with its http://
            guard let host = url.host(), !host.isEmpty, !bare || host.contains(".") else { return nil }
            return url
        }
        return ["file", "javascript", "data"].contains(scheme) ? nil : url          // an app's own links, such as spotify:
    }

    private static let fileEndings = Set("""
        pdf txt doc docx docm xls xlsx xlsm ppt pptx csv rtf odt ods odp pages numbers key epub tex ics vcf eml jpg jpeg png gif heic webp svg tif tiff bmp psd raw \
        mkv avi wav flac aac ogg rar tar gz tgz dmg pkg iso bak tmp js ts json html css xml yml yaml toml ini cfg conf log sql db swift java go cpp php rb kt dwg dxf stl step
        """.split(separator: " ").map(String.init))
    /// Endings of files and of websites alike: readme.md, bun.sh.
    private static let eitherEndings: Set<String> = ["md", "py", "sh", "rs", "zip", "mov"]

    enum Certainty { case typedInFull, likely, maybeFile }

    /// The address when the text is one: with http(s), or like "novrin.org/apps".
    static func typed(_ text: String) -> (url: URL, certainty: Certainty)? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.contains(where: \.isWhitespace) else { return nil }
        let certain = t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") || t.lowercased().hasPrefix("www.")
        // A file's name, more likely than a website's
        let end = t.contains("/") ? "" : t.split(separator: ".").last?.lowercased() ?? ""
        if !certain, fileEndings.contains(end) { return nil }
        guard certain || t.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(:\d+)?(\/.*)?/) != nil, let url = fill(t, with: "") else { return nil }
        return (url, certain ? .typedInFull : eitherEndings.contains(end) ? .maybeFile : .likely)
    }
}
