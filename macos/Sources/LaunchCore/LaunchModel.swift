import Foundation
import Observation

/// What the search panel shows, and what ↩ does.
@MainActor @Observable public final class LaunchModel {
    public var query = "" { didSet { if query != oldValue { typed() } } }
    public private(set) var rows: [Row] = []
    public private(set) var selection = 0
    public var message: String?
    /// Changes each time the panel opens, which puts the cursor back in the field.
    public private(set) var opened = 0
    /// Carries out a row. The second value asks to show its file in Finder instead.
    @ObservationIgnored public var perform: (Row, Bool) -> Void = { _, _ in }

    @ObservationIgnored public let store: LaunchStore
    @ObservationIgnored private var catalog: [Entry] = []
    @ObservationIgnored private var files: [Row] = []
    @ObservationIgnored private var moved = false
    @ObservationIgnored private var searching: Task<Void, Never>?
    @ObservationIgnored private var lookingForFiles = false
    /// ↩ or ⌘↩ came before the files did, with only something on the web to choose.
    @ObservationIgnored private var waiting: Waiting?
    private enum Waiting { case open, showInFinder }
    /// Tells a search from the ones before it, also when the text is the same again.
    @ObservationIgnored private var search = 0
    /// What was on screen just before files were added, for keys pressed at that moment.
    @ObservationIgnored private var before: (rows: [Row], until: Date)?
    @ObservationIgnored private let findFiles: @Sendable (String) async -> [Row]
    @ObservationIgnored private let calculator: Calculator
    @ObservationIgnored private let units: Units
    @ObservationIgnored private let patience: Duration

    public init(store: LaunchStore, locale: Locale = .current, patience: Duration = .milliseconds(900),
                findFiles: @escaping @Sendable (String) async -> [Row] = Files.search) {
        self.store = store
        self.findFiles = findFiles
        self.patience = patience
        calculator = Calculator(locale: locale)
        units = Units(locale: locale)
    }

    public var selected: Row? { rows.indices.contains(selection) ? rows[selection] : nil }

    public func setCatalog(_ entries: [Entry]) {
        catalog = entries
        refresh()
    }

    public func open() {
        query = ""
        typed()
        opened += 1
    }

    /// Stops what is still running when the panel closes.
    public func close() { stopSearch() }

    public func move(_ by: Int) {
        guard !rows.isEmpty else { return }
        moved = true
        waiting = nil
        selection = min(max(selection + by, 0), rows.count - 1)
    }

    /// ↩
    public func openSelected(inFinder: Bool = false) {
        guard let row = selected else { return }
        // Someone who types a file's name and ↩ in one go wants the file, not a web search for it
        if lookingForFiles, !moved, row.id == "web" || row.id == "address" && WebAddress.typed(query)?.certainty != .typedInFull { waiting = inFinder ? .showInFinder : .open; return }
        choose(row, inFinder: inFinder)
    }

    /// ⌘1 to ⌘9. Files that arrived a moment ago may have moved the row the user was looking at.
    public func pick(_ place: Int) {
        let seen = before.flatMap { store.now() < $0.until ? $0.rows : nil } ?? rows
        if seen.indices.contains(place) { choose(seen[place]) }
    }

    public func choose(_ row: Row, inFinder: Bool = false) {
        waiting = nil
        if inFinder, row.file == nil { return }
        if case .fill(let text) = row.target { query = text; return }
        if ["item:", "settings:", "system:", "action:"].contains(where: row.id.hasPrefix) { store.record(row.id, query: typedKeyword ?? query) }
        perform(row, inFinder)
    }

    /// Called when the item turned out to be gone.
    public func failed(_ row: Row, _ why: String) {
        store.forget(row.id)
        message = why
    }

    /// "yt cats" is remembered as "yt": what is looked for is nobody's business.
    private var typedKeyword: String? { action(in: query).map { $0.0.keyword } }

    private func typed() {
        message = nil
        moved = false
        files = []
        before = nil
        stopSearch()
        let text = query.trimmingCharacters(in: .whitespaces)
        if store.settings.findFiles, SearchName(text).joined.count >= 2, action(in: query) == nil { startSearch(text) }
        refresh()
    }

    private func startSearch(_ text: String) {
        lookingForFiles = true
        let mine = search
        let find = findFiles, patience = patience
        searching = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))          // not for every letter of a fast typist
            guard !Task.isCancelled else { return }
            let late = Task { [weak self] in
                try? await Task.sleep(for: patience)
                self?.found(nil, search: mine)
            }
            let rows = await find(text)
            late.cancel()
            self?.found(rows, search: mine)
        }
    }

    private func stopSearch() {
        searching?.cancel()
        searching = nil
        search += 1
        lookingForFiles = false
        waiting = nil
    }

    /// Nil when the search is taking too long; the files may still follow.
    private func found(_ found: [Row]?, search: Int) {
        guard search == self.search else { return }
        lookingForFiles = false
        if let found, !found.isEmpty {
            before = (rows, store.now().addingTimeInterval(0.4))
            files = found
            refresh()
        }
        guard let wanted = waiting else { return }
        waiting = nil
        openSelected(inFinder: wanted == .showInFinder)
    }

    // MARK: The list

    private func refresh() {
        let kept = moved ? selected?.id : nil
        rows = build()
        selection = kept.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0
    }

    private func build() -> [Row] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return recent() }
        var out: [Row] = []
        if let answer = answer(text) { out.append(answer) }
        let address = WebAddress.typed(text)
        if let address, address.certainty == .typedInFull { out.append(Self.page(address.url)) }
        if let (action, words) = action(in: query) { out.append(action.row(words: words)) }
        out += matches(text)
        out += files
        if let address, address.certainty == .likely { out.append(Self.page(address.url)) }
        if let url = WebAddress.fill(store.settings.engine.address, with: text) {
            out.append(Row(id: "web", title: "Search the web for “\(text)”", detail: store.settings.engine.title, picture: .symbol("magnifyingglass"), target: .web(url)))
        }
        if let address, address.certainty == .maybeFile { out.append(Self.page(address.url)) }
        var seen = Set<String>()
        return out.filter { seen.insert($0.id).inserted }
    }

    private static func page(_ url: URL) -> Row {
        Row(id: "address", title: "Open " + url.absoluteString, detail: "Web page", picture: .symbol("globe"), target: .web(url))
    }

    private func answer(_ text: String) -> Row? {
        if let a = units.answer(text) {
            return Row(id: "answer", title: calculator.show(a.value) + " " + a.unit, detail: a.asked + " · ↩ copies the number", picture: .symbol("arrow.left.arrow.right"),
                       target: .copy(calculator.copy(a.value)))
        }
        guard let v = calculator.answer(text) else { return nil }
        return Row(id: "answer", title: calculator.show(v), detail: text + " · ↩ copies the answer", picture: .symbol("equal"), target: .copy(calculator.copy(v)))
    }

    /// The quick action whose keyword starts the text, and the words after it.
    private func action(in text: String) -> (QuickAction, String)? {
        let parts = text.drop(while: \.isWhitespace).split(maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: \.isWhitespace)
        guard let first = parts.first, !first.isEmpty, let a = store.actions.first(where: { !$0.keyword.isEmpty && $0.keyword.lowercased() == first.lowercased() }) else { return nil }
        let words = parts.count == 2 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        return words.isEmpty || a.takesWords ? (a, words) : nil
    }

    private func matches(_ text: String) -> [Row] {
        let name = SearchName(text), now = store.now(), usage = store.settings.learn ? store.usage : Usage()
        let pick = usage.picks[name.joined]
        var scored = (catalog + store.actions.map { Entry($0.row) }).compactMap { e -> (Row, Double)? in
            guard let fit = e.score(name) else { return nil }
            return (e.row, fit + 0.15 * usage.weight(e.row.id, at: now) + (pick == e.row.id ? 0.5 : 0))
        }
        // A file opened before after typing this
        if let pick, let row = file(pick), !scored.contains(where: { $0.0.id == pick }) { scored.append((row, 1.4)) }
        return scored.sorted { ($0.1, $1.0.title) > ($1.1, $0.0.title) }.prefix(8).map(\.0)
    }

    private func recent() -> [Row] {
        guard store.settings.learn else { return [] }
        let known = Dictionary((catalog.map(\.row) + store.actions.map(\.row)).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return Array(store.usage.ranked(at: store.now()).lazy.compactMap { known[$0] ?? self.file($0) }.prefix(8))
    }

    private func file(_ id: String) -> Row? {
        guard id.hasPrefix("item:") else { return nil }
        let path = String(id.dropFirst(5))
        guard !path.lowercased().hasSuffix(".app"), FileManager.default.fileExists(atPath: path) else { return nil }
        return Entry.file(URL(fileURLWithPath: path))
    }
}
