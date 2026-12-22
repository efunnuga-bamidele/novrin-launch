import Foundation
import NovrinKit
import Observation

/// Settings, quick actions and the record of use, each in its own file.
@MainActor @Observable public final class LaunchStore {
    public private(set) var settings = LaunchSettings()
    public private(set) var actions: [QuickAction] = []
    public private(set) var usage = Usage()
    public var problem: String?
    @ObservationIgnored private let settingsFile: JSONStore<LaunchSettings>
    @ObservationIgnored private let actionsFile: JSONStore<[QuickAction]>
    @ObservationIgnored private let usageFile: JSONStore<Usage>
    /// True until settings have been saved once.
    @ObservationIgnored public private(set) var isNew = false
    /// Files that are there but cannot be read; saving would lose them.
    @ObservationIgnored private var locked = Set<String>()
    @ObservationIgnored let now: () -> Date

    public init(folder: AppFolder, now: @escaping () -> Date = { .now }) {
        self.now = now
        settingsFile = JSONStore(folder: folder, name: "settings.json")
        actionsFile = JSONStore(folder: folder, name: "actions.json")
        usageFile = JSONStore(folder: folder, name: "usage.json")
        settings = load(settingsFile, "settings") ?? LaunchSettings()
        actions = load(actionsFile, "quick actions", first: QuickAction.examples) ?? []
        usage = load(usageFile, "list of what you open") ?? Usage()
    }

    private func load<T>(_ file: JSONStore<T>, _ what: String, first: T? = nil) -> T? {
        do {
            switch try file.load() {
            case .value(let v): return v
            case .missing:
                if file.name == settingsFile.name { isNew = true }
                return first
            case .damaged(let kept):
                report("The \(what) could not be read, so Launch started again without them. The old file is kept as “\(kept.lastPathComponent)”.")
                return first
            }
        } catch {
            locked.insert(file.name)
            report("The \(what) could not be opened. Changes to them will not be saved. \(error.localizedDescription)")
            return first
        }
    }

    private func report(_ text: String) { problem = [problem, text].compactMap { $0 }.joined(separator: "\n") }

    private func save<T>(_ value: T, _ file: JSONStore<T>) {
        guard !locked.contains(file.name) else { return }
        do { try file.save(value) } catch { problem = "Launch could not save your changes. \(error.localizedDescription)" }
    }

    public func update(_ change: (inout LaunchSettings) -> Void) {
        var new = settings
        change(&new)
        guard new != settings || isNew else { return }          // the first choice is kept even when it is the usual one
        settings = new
        isNew = false
        save(new, settingsFile)
    }

    /// Adds or replaces. Returns what is wrong with it, or nil.
    public func save(_ action: QuickAction) -> String? {
        var a = action
        a.name = a.name.trimmingCharacters(in: .whitespaces)
        a.keyword = a.keyword.trimmingCharacters(in: .whitespaces)
        a.value = a.value.trimmingCharacters(in: .whitespaces)
        if let problem = a.problem(among: actions) { return problem }
        if let i = actions.firstIndex(where: { $0.id == a.id }) { actions[i] = a } else { actions.append(a) }
        save(actions, actionsFile)
        return nil
    }

    public func delete(_ id: UUID) {
        actions.removeAll { $0.id == id }
        save(actions, actionsFile)
        forget("action:" + id.uuidString)
    }

    func record(_ id: String, query: String) {
        guard settings.learn else { return }
        usage.record(id, query: query, at: now())
        save(usage, usageFile)
    }

    func forget(_ id: String) {
        guard usage.uses[id] != nil else { return }
        usage.forget(id)
        save(usage, usageFile)
    }

    public func forgetAll() {
        usage = Usage()
        save(usage, usageFile)
        // Damaged copies set aside earlier hold the same record
        let folder = usageFile.folder.url
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(usageFile.name + ".damaged-") {
            do { try FileManager.default.removeItem(at: folder.appendingPathComponent(name)) } catch { report("“\(name)” could not be deleted. \(error.localizedDescription)") }
        }
    }
}
