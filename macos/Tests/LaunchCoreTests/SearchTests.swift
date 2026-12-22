import Foundation
import NovrinKit
import Testing
@testable import LaunchCore

private func score(_ q: String, _ name: String) -> Double { Match.score(SearchName(q), SearchName(name)) ?? 0 }

@Suite struct MatchTests {
    @Test func order() {
        #expect(score("notes", "Notes") > score("note", "Notes"))
        #expect(score("note", "Notes") > score("stu", "Visual Studio Code"))
        #expect(score("stu", "Visual Studio Code") > score("vsc", "Visual Studio Code"))
        #expect(score("vsc", "Visual Studio Code") > score("ote", "Notes"))
        #expect(score("ote", "Notes") > score("phtshp", "Photoshop"))
        #expect(score("phtshp", "Photoshop") > 0)
    }
    @Test func spelling() {
        #expect(score("wifi", "Wi\u{2011}Fi") == 1)
        #expect(score("what", "\u{200E}WhatsApp") > 0.8)
        #expect(score("resume", "Résumé") == 1)
        #expect(score("code visual", "Visual Studio Code") > 0.7)
        #expect(score("", "Notes") == 0 && score("--", "Notes") == 0 && score("xyz", "Notes") == 0 && score("nts", "Calendar entries") == 0)
    }
}

@Suite struct CatalogTests {
    @Test func findsAppsInFoldersButNotInsideApps() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("launch-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for p in ["One.app/Contents/Helper.app", "Suite/Two.app", ".Hidden.app", "Notes"] { try FileManager.default.createDirectory(at: root.appendingPathComponent(p), withIntermediateDirectories: true) }
        #expect(Set(Catalog.apps(in: [root]).map(\.row.title)) == ["One", "Two"])
        #expect(Catalog.apps(in: [root.appendingPathComponent("missing")]).isEmpty)
    }
    @Test func thisMac() {
        let titles = Catalog.load().map(\.row)
        #expect(titles.count { $0.title == "Safari" } == 1)
        #expect(titles.contains { $0.title == "Finder" })
        #expect(titles.contains { $0.id == "settings:com.apple.Displays-Settings.extension" })
        #expect(Set(titles.map(\.id)).count == titles.count)
    }
}

@Suite struct FileTests {
    @Test func whatIsLeftOut() {
        func w(_ p: String) -> Bool { Files.wanted("/Users/a/" + p, home: "/Users/a") }
        #expect(w("Documents/Bill.pdf") && w("Library/Mobile Documents/com~apple~CloudDocs/Bill.pdf") && w("Work/plan.key"))
        #expect(!w("Library/Caches/x") && !w("Library") && !w("code/.git/config") && !w("code/node_modules/x/index.js") && !w("My.app") && !w("My.app/Contents/Info.plist") && !Files.wanted("/etc/hosts", home: "/Users/a"))
    }
    @Test func searchTextCannotBreakOut() {
        #expect(Files.escaped("a\"b*c\\d?") == "a\\\"b\\*c\\\\d\\?")
        #expect(Files.find("zz\" || kMDItemFSName == \"*").isEmpty)
    }
}

@Suite struct ActionTests {
    @Test func addresses() {
        let yt = QuickAction(name: "YouTube", keyword: "yt", value: "https://www.youtube.com/results?search_query={query}")
        #expect(yt.address(for: "tom & jerry #1")?.absoluteString == "https://www.youtube.com/results?search_query=tom%20%26%20jerry%20%231")
        #expect(WebAddress.fill("novrin.org/apps", with: "")?.absoluteString == "https://novrin.org/apps")
        #expect(WebAddress.fill("spotify:search:{query}", with: "a")?.absoluteString == "spotify:search:a")
        for bad in ["", "hello", "javascript:alert(1)", "file:///etc/hosts", "https://"] { #expect(WebAddress.fill(bad, with: "") == nil, "\(bad)") }
        #expect(WebAddress.typed("novrin.org")?.certainty == .likely && WebAddress.typed("https://novrin.org")?.certainty == .typedInFull)
        #expect(WebAddress.typed("http://nas/private?token=abc")?.certainty == .typedInFull && WebAddress.typed("http://[::1]:3000/")?.certainty == .typedInFull)
        for file in ["report.pdf", "main.go", "notes.TXT", "archive.tar.gz", "photo.psd", "budget.xlsm"] { #expect(WebAddress.typed(file) == nil, "\(file)") }
        for either in ["readme.md", "bun.sh", "docs.rs"] { #expect(WebAddress.typed(either)?.certainty == .maybeFile, "\(either)") }
        #expect(WebAddress.typed("linear.app")?.certainty == .likely && WebAddress.typed("bun.sh/docs")?.certainty == .likely)
        #expect(WebAddress.typed("hello") == nil && WebAddress.typed("e.g. this") == nil && WebAddress.typed("3.14") == nil)
    }
    @Test func problems() {
        let a = QuickAction(name: "A", keyword: "a", value: "https://a.com")
        #expect(a.problem(among: [a]) == nil)
        #expect(QuickAction(name: "B", keyword: "A", value: "https://b.com").problem(among: [a]) != nil)
        #expect(QuickAction(name: " ", value: "https://b.com").problem(among: []) != nil)
        #expect(QuickAction(name: "B", keyword: "two words", value: "https://b.com").problem(among: []) != nil)
        #expect(QuickAction(name: "B", value: "https://b.com/{query}").problem(among: []) != nil)
        #expect(QuickAction(name: "B", kind: .item).problem(among: []) != nil)
        for e in QuickAction.examples { #expect(e.problem(among: QuickAction.examples) == nil) }
    }
}

@MainActor final class Rig {
    let folder = AppFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("launch-\(UUID().uuidString)", isDirectory: true))
    var time = Date(timeIntervalSince1970: 1_800_000_000)
    var done: [(Row, Bool)] = []
    lazy var store = reopen()
    lazy var model = make { _ in [] }
    func reopen() -> LaunchStore { LaunchStore(folder: folder) { [unowned self] in time } }
    func make(patience: Duration = .seconds(5), _ find: @escaping @Sendable (String) async -> [Row]) -> LaunchModel {
        let m = LaunchModel(store: store, locale: Locale(identifier: "en_NG"), patience: patience, findFiles: find)
        m.setCatalog(["Notes", "Numbers", "Novrin Solar", "Safari"].map { Entry(Row(id: "item:/Applications/\($0).app", title: $0, detail: "App", picture: .symbol("app"), target: .item(URL(fileURLWithPath: "/Applications/\($0).app")))) })
        m.perform = { [unowned self] in done.append(($0, $1)) }
        return m
    }
    func remove() { try? FileManager.default.removeItem(at: folder.url) }
    func until(_ what: () -> Bool) async { for _ in 0..<400 where !what() { try? await Task.sleep(for: .milliseconds(5)) } }
}

@MainActor @Suite struct ModelTests {
    nonisolated static let report = Entry.file(URL(fileURLWithPath: "/Users/a/Report.pdf"))

    @Test func theUsualRows() {
        let rig = Rig(); defer { rig.remove() }
        rig.model.query = "no"
        #expect(rig.model.rows.map(\.title).prefix(2) == ["Notes", "Novrin Solar"])
        #expect(rig.model.rows.last?.id == "web")
        rig.model.query = "2+2"
        #expect(rig.model.selected?.target == .copy("4"))
        rig.model.query = "novrin.org"
        #expect(rig.model.rows.contains { $0.target == .web(URL(string: "https://novrin.org")!) })
        rig.model.query = "   "
        #expect(rig.model.rows.isEmpty)
    }

    @Test func keywords() {
        let rig = Rig(); defer { rig.remove() }
        rig.model.query = "yt"
        rig.model.openSelected()
        #expect(rig.model.query == "yt " && rig.done.isEmpty)
        rig.model.query = "YT lofi beats"
        #expect(rig.model.selected?.title == "YouTube: lofi beats")
        rig.model.openSelected()
        #expect(rig.done.first?.0.target == .web(URL(string: "https://www.youtube.com/results?search_query=lofi%20beats")!))
        #expect(rig.store.usage.picks == ["yt": rig.done[0].0.id])
    }

    @Test func learnsAndForgets() {
        let rig = Rig(); defer { rig.remove() }
        rig.model.query = "n"
        #expect(rig.model.selected?.title != "Numbers")
        rig.model.choose(rig.model.rows.first { $0.title == "Numbers" }!)
        rig.model.query = "n"          // the same text again, in a new opening
        rig.model.open(); rig.model.query = "n"
        #expect(rig.model.selected?.title == "Numbers")
        rig.model.open()
        #expect(rig.model.rows.map(\.title) == ["Numbers"])
        #expect(rig.reopen().usage == rig.store.usage)
        rig.store.update { $0.learn = false }
        rig.model.open()
        #expect(rig.model.rows.isEmpty)
        rig.store.update { $0.learn = true }
        rig.store.forgetAll()
        #expect(rig.reopen().usage.isEmpty)
    }

    @Test func nothingIsRecordedWhenLearningIsOff() {
        let rig = Rig(); defer { rig.remove() }
        rig.store.update { $0.learn = false }
        rig.model.query = "notes"
        rig.model.openSelected()
        #expect(rig.done.count == 1 && rig.store.usage.isEmpty)
    }

    @Test func filesComeAfterAppsAndKeepTheSelection() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { _ in [Self.report] }
        model.query = "no"
        model.move(1)
        let chosen = model.selected
        await rig.until { model.rows.contains(Self.report) }
        #expect(model.selected == chosen)
        #expect(model.rows.map(\.id).suffix(2) == [Self.report.id, "web"])
    }

    @Test func returnWaitsForTheFile() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { _ in [Self.report] }
        model.query = "report"
        model.openSelected()
        #expect(rig.done.isEmpty)
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0) == [Self.report])
    }

    @Test func commandReturnRemembersToShowInFinder() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { _ in [Self.report] }
        model.query = "report"
        model.openSelected(inFinder: true)
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0) == [Self.report] && rig.done.first?.1 == true)
        let empty = rig.make { _ in [] }
        empty.query = "report"
        empty.openSelected(inFinder: true)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(rig.done.count == 1)                   // nothing found: the words do not go to the web
    }

    @Test func returnOnAGuessedAddressWaitsToo() async {
        let rig = Rig(); defer { rig.remove() }
        let file = Entry.file(URL(fileURLWithPath: "/Users/a/plan.final"))
        let model = rig.make { _ in [file] }
        model.query = "plan.final"
        #expect(model.selected?.id == "address")
        model.openSelected()
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0) == [file])
        model.query = "https://plan.final"
        model.openSelected()
        #expect(rig.done.last?.0.id == "address")      // no doubt, no waiting
    }

    @Test func aMissingReadmeIsNotOpenedAsAWebsite() async {
        let rig = Rig(); defer { rig.remove() }
        rig.model.query = "readme.md"
        #expect(rig.model.rows.map(\.id) == ["web", "address"])
        rig.model.openSelected()
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0.id) == ["web"])
    }

    @Test func numbersPickWhatWasOnScreen() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { _ in [Self.report] }
        model.query = "safari"
        #expect(model.rows.map(\.id).last == "web" && model.rows.count == 2)
        await rig.until { model.rows.count == 3 }
        model.pick(1)
        #expect(rig.done.last?.0.id == "web")
        rig.time += 1
        model.pick(1)
        #expect(rig.done.last?.0 == Self.report)
    }

    @Test func anOldTimerDoesNotCount() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make(patience: .milliseconds(300)) { _ in try? await Task.sleep(for: .milliseconds(200)); return Task.isCancelled ? [] : [Self.report] }
        model.query = "report"
        try? await Task.sleep(for: .milliseconds(200))
        model.query = "repor"
        model.query = "report"
        model.openSelected()                           // the first search's time runs out before this one is done
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0) == [Self.report])
    }

    @Test func aSumStillFindsFiles() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { _ in [Self.report] }
        model.query = "12/25"
        await rig.until { model.rows.contains(Self.report) }
        #expect(model.rows.map(\.id) == ["answer", Self.report.id, "web"])
    }

    @Test func returnDoesNotWaitForEver() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make(patience: .milliseconds(30)) { _ in try? await Task.sleep(for: .seconds(1)); return [] }
        model.query = "report"
        model.openSelected()
        await rig.until { !rig.done.isEmpty }
        #expect(rig.done.map(\.0.id) == ["web"])
    }

    @Test func oldAnswersAreDropped() async {
        let rig = Rig(); defer { rig.remove() }
        let model = rig.make { text in if text == "report" { try? await Task.sleep(for: .milliseconds(150)); return [Self.report] }; return [] }
        model.query = "report"
        try? await Task.sleep(for: .milliseconds(90))
        model.query = "safari"
        try? await Task.sleep(for: .milliseconds(200))
        #expect(!model.rows.contains(Self.report))
        model.query = "report"
        model.openSelected()
        model.close()                                  // closed before the file was found: nothing may open
        try? await Task.sleep(for: .milliseconds(300))
        #expect(rig.done.isEmpty)
    }

    @Test func aMissingFileIsForgotten() throws {
        let rig = Rig(); defer { rig.remove() }
        try rig.folder.write(Data(), to: "Gone.txt")
        let row = Entry.file(rig.folder.file("Gone.txt"))
        rig.model.query = "gone"
        rig.model.choose(row)
        rig.model.open(); rig.model.query = "gone"
        #expect(rig.model.selected == row)
        rig.model.failed(row, "It is gone.")
        #expect(rig.store.usage.isEmpty && rig.model.message == "It is gone.")
    }
}

@MainActor @Suite struct StoreTests {
    @Test func actionsAreKept() {
        let rig = Rig(); defer { rig.remove() }
        #expect(rig.store.actions.map(\.keyword) == ["yt", "wiki", "map"])
        #expect(rig.store.save(QuickAction(name: " Bank ", keyword: "bank", value: "bank.example")) == nil)
        rig.store.delete(rig.store.actions[0].id)
        #expect(rig.reopen().actions.map(\.name) == ["Wikipedia", "Maps", "Bank"])
        rig.store.actions.forEach { rig.store.delete($0.id) }
        #expect(rig.reopen().actions.isEmpty)          // the examples do not come back
    }
    @Test func damagedAndPartialFiles() throws {
        let rig = Rig(); defer { rig.remove() }
        try rig.folder.write(Data("{nonsense".utf8), to: "actions.json")
        try rig.folder.write(Data(#"{"findFiles":false,"engine":"altavista"}"#.utf8), to: "settings.json")
        #expect(rig.store.problem?.contains("quick actions") == true)
        #expect(rig.store.settings.findFiles == false && rig.store.settings.engine == .duckDuckGo && rig.store.settings.learn)
        let names = try FileManager.default.contentsOfDirectory(atPath: rig.folder.url.path)
        #expect(names.contains { $0.hasPrefix("actions.json.damaged-") })
        try rig.folder.write(Data("{nonsense".utf8), to: "actions.json")
        try rig.folder.write(Data("{nonsense".utf8), to: "usage.json")
        let again = rig.reopen()
        #expect(again.problem?.contains("quick actions") == true && again.problem?.contains("what you open") == true)
        again.forgetAll()
        let left = try FileManager.default.contentsOfDirectory(atPath: rig.folder.url.path)
        #expect(!left.contains { $0.hasPrefix("usage.json.damaged-") } && left.contains { $0.hasPrefix("actions.json.damaged-") })
    }
    @Test func knowsAFirstStart() {
        let rig = Rig(); defer { rig.remove() }
        #expect(rig.store.isNew)
        rig.store.update { $0.shortcut = LaunchSettings.shortcuts[0] }
        #expect(!rig.store.isNew && !rig.reopen().isNew && rig.reopen().settings.shortcut == LaunchSettings.shortcuts[0])
    }
    @Test func useIsLimited() {
        var u = Usage()
        for i in 0..<900 { u.record("item:\(i)", query: "q\(i)", at: Date(timeIntervalSince1970: Double(i))) }
        #expect(u.uses.count == Usage.maximum && u.picks.count == Usage.maximum && u.pickOrder.count == Usage.maximum && u.uses["item:899"] != nil)
    }
}
