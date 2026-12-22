import AppKit
import LaunchCore
import NovrinKit
import Observation

/// Launch as a whole: what it finds, the shortcut, the panel, and opening things.
@MainActor @Observable final class LaunchTool {
    let store: LaunchStore
    let model: LaunchModel
    private(set) var shortcutWorks = true
    @ObservationIgnored private var loaded = Date.distantPast
    @ObservationIgnored private var loading = false
    @ObservationIgnored private lazy var panel = LaunchPanelController(tool: self)

    init(folder: AppFolder) {
        store = LaunchStore(folder: folder)
        model = LaunchModel(store: store)
        model.perform = { [weak self] in self?.open($0, inFinder: $1) }
    }

    func start() {
        let choices = store.isNew ? LaunchSettings.shortcuts : [store.settings.shortcut]
        let free = choices.first { register($0) }
        shortcutWorks = free != nil
        if let free { store.update { $0.shortcut = free } }
        refreshCatalog()
        _ = panel               // made now, so the first press is as quick as the rest
    }

    func openPanel() { panel.show() }

    /// Returns a message when macOS refuses the shortcut; the old one then stays.
    func changeShortcut(_ combo: KeyCombo) -> String? {
        guard combo != store.settings.shortcut || !shortcutWorks else { return nil }
        guard register(combo) else { return "\(combo.label) is taken by another app" }
        shortcutWorks = true
        store.update { $0.shortcut = combo }
        return nil
    }

    private func register(_ combo: KeyCombo) -> Bool { HotKeys.shared.set(combo, for: "launch") { [weak self] in self?.panel.toggle() } }

    /// Apps come and go; a look takes a fraction of a second and happens in the background.
    func refreshCatalog() {
        guard !loading, Date.now.timeIntervalSince(loaded) > 20 else { return }
        loading = true
        Task {
            model.setCatalog(await Task.detached(priority: .userInitiated) { Catalog.load() }.value)
            loaded = .now
            loading = false
        }
    }

    private func open(_ row: Row, inFinder: Bool) {
        panel.hide()
        let failed: @MainActor @Sendable (String) -> Void = { [weak self] why in
            self?.panel.show()
            self?.model.failed(row, why)
        }
        switch row.target {
        case .item(let url):
            guard FileManager.default.fileExists(atPath: url.path) else { return failed("“\(row.title)” is no longer there.") }
            if inFinder { NSWorkspace.shared.activateFileViewerSelecting([url]); return }
            NSWorkspace.shared.open(url, configuration: .init()) { _, error in
                if let why = error?.localizedDescription { Task { @MainActor in failed(why) } }
            }
        case .settings(let url), .web(let url):
            if !NSWorkspace.shared.open(url) { failed("Nothing on this Mac can open that address.") }
        case .shortcut(let name):
            var link = URLComponents(string: "shortcuts://run-shortcut")
            link?.queryItems = [URLQueryItem(name: "name", value: name)]
            if let url = link?.url, !NSWorkspace.shared.open(url) { failed("The Shortcuts app could not be opened.") }
        case .system(let command): run(command, failed)
        case .copy(let text):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case .fill: break
        }
    }

    private func run(_ command: SystemCommand, _ failed: @escaping @MainActor @Sendable (String) -> Void) {
        let process = Process()
        switch command {
        case .screenSaver: (process.executableURL, process.arguments) = (URL(fileURLWithPath: "/usr/bin/open"), ["-a", "ScreenSaverEngine"])
        case .displayOff: (process.executableURL, process.arguments) = (URL(fileURLWithPath: "/usr/bin/pmset"), ["displaysleepnow"])
        case .sleep: (process.executableURL, process.arguments) = (URL(fileURLWithPath: "/usr/bin/pmset"), ["sleepnow"])
        }
        process.terminationHandler = { p in if p.terminationStatus != 0 { Task { @MainActor in failed("macOS did not allow that.") } } }
        do { try process.run() } catch { failed(error.localizedDescription) }
    }
}
