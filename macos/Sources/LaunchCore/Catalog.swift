import Foundation

/// The apps, settings pages and commands on this Mac. Read straight from disk, so it works with Spotlight switched off.
public enum Catalog {
    public static func load() -> [Entry] { apps() + settings() + commands }

    static let appFolders = [
        "/Applications", "/System/Applications", "/System/Library/CoreServices/Applications",
        NSHomeDirectory() + "/Applications", "/System/Cryptexes/App/System/Applications",
    ].map { URL(fileURLWithPath: $0, isDirectory: true) }

    static func apps(in folders: [URL] = appFolders) -> [Entry] {
        var found: [URL] = []
        for folder in folders { search(folder, depth: 0, into: &found) }
        if folders == appFolders { found.append(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")) }
        var seen = Set<String>(), names = Set<String>()
        return found.compactMap { url in
            // macOS shows Safari in /Applications but keeps it elsewhere, so it can turn up twice
            let name = url.lastPathComponent
            guard seen.insert(url.resolvingSymlinksInPath().path).inserted, !(url.path.hasPrefix("/System/Cryptexes/") && names.contains(name)) else { return nil }
            names.insert(name)
            let file = url.deletingPathExtension().lastPathComponent
            var title = FileManager.default.displayName(atPath: url.path)
            if title.lowercased().hasSuffix(".app") { title.removeLast(4) }
            let row = Row(id: "item:" + url.path, title: title, detail: "App", picture: .file(url.path), target: .item(url))
            return Entry(row, names: file == title ? [] : [file])
        }
    }

    private static func search(_ folder: URL, depth: Int, into found: inout [URL]) {
        let inside = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        for url in inside {
            if url.pathExtension.lowercased() == "app" { found.append(url) } else if depth < 2, url.pathExtension.isEmpty, (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                search(url, depth: depth + 1, into: &found)
            }
        }
    }

    // MARK: System Settings

    private static let extensions = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions", isDirectory: true)
    /// Pages with names not meant to be read, or that only appear with special equipment.
    private static let hidden: Set<String> = ["com.apple.HeadphoneSettings", "com.apple.FollowUpSettings.FollowUpSettingsExtension", "com.apple.CD-DVD-Settings.extension",
                                              "com.apple.Classroom-Settings.extension", "com.apple.ClassKit-Settings.extension", "com.apple.Touch-Settings.extension"]
    private static let renamed = ["com.apple.Battery-Settings.extension": "Battery"]
    private static let hints: [String: [String]] = [
        "com.apple.Displays-Settings.extension": ["screen", "monitor", "resolution", "brightness", "night shift"],
        "com.apple.Battery-Settings.extension": ["power", "energy"],
        "com.apple.Appearance-Settings.extension": ["dark mode", "theme"],
        "com.apple.Sound-Settings.extension": ["volume", "audio", "speaker", "microphone"],
        "com.apple.Wallpaper-Settings.extension": ["background", "screen saver"],
        "com.apple.Desktop-Settings.extension": ["hot corners", "stage manager", "widgets"],
        "com.apple.Users-Groups-Settings.extension": ["account", "password"],
        "com.apple.Touch-ID-Settings.extension": ["fingerprint"],
        "com.apple.Localization-Settings.extension": ["region", "currency"],
        "com.apple.Date-Time-Settings.extension": ["clock", "time zone"],
        "com.apple.Print-Scan-Settings.extension": ["printer", "scanner"],
        "com.apple.LoginItems-Settings.extension": ["startup", "background"],
        "com.apple.Software-Update-Settings.extension": ["upgrade", "macos version"],
        "com.apple.wifi-settings-extension": ["internet", "wireless"],
        "com.apple.SystemProfiler.AboutExtension": ["about this mac", "serial number", "version"],
        "com.apple.settings.Storage": ["disk space"],
        "com.apple.Time-Machine-Settings.extension": ["backup"],
    ]
    private static let privacy = [("Accessibility Permission", "Privacy_Accessibility"), ("Screen Recording Permission", "Privacy_ScreenCapture"), ("Full Disk Access", "Privacy_AllFiles"),
                                  ("Camera Permission", "Privacy_Camera"), ("Microphone Permission", "Privacy_Microphone"), ("Location Services", "Privacy_LocationServices")]

    static func settings() -> [Entry] {
        func entry(_ name: String, _ address: String, picture: String, hints: [String]) -> Entry? {
            guard let url = URL(string: "x-apple.systempreferences:" + address) else { return nil }
            return Entry(Row(id: "settings:" + address, title: name, detail: "System Settings", picture: .file(picture), target: .settings(url)), hints: hints)
        }
        // The Mac's own list, so the names follow its language and nothing is offered that this macOS does not have
        let pages = (try? FileManager.default.contentsOfDirectory(at: extensions, includingPropertiesForKeys: nil)) ?? []
        return pages.flatMap { page -> [Entry] in
            guard let bundle = Bundle(url: page), let id = bundle.bundleIdentifier, !hidden.contains(id), let info = bundle.infoDictionary,
                  let attributes = info["EXAppExtensionAttributes"] as? [String: Any], attributes["EXExtensionPointIdentifier"] as? String == "com.apple.Settings.extension.ui",
                  (attributes["SettingsExtensionAttributes"] as? [String: Any])?["allowsXAppleSystemPreferencesURLScheme"] as? Bool == true else { return [] }
            let name = renamed[id] ?? bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String ?? info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String
            guard let name else { return [] }
            let extra = id == "com.apple.settings.PrivacySecurity.extension" ? privacy.compactMap { entry($0.0, id + "?" + $0.1, picture: page.path, hints: ["privacy"]) } : []
            return [entry(name, id, picture: page.path, hints: hints[id] ?? [])].compactMap { $0 } + extra
        }
    }

    static let commands = SystemCommand.allCases.map {
        Entry(Row(id: "system:" + $0.rawValue, title: $0.title, detail: "Mac", picture: .symbol($0.symbol), target: .system($0)), hints: $0 == .sleep ? [] : ["lock"])
    }
}
