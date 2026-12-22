import AppKit
import LaunchCore
import NovrinKit
import NovrinUI
import SwiftUI

@MainActor @Observable final class Navigation {
    var section: String
    init() {
        section = "home"
        #if DEBUG
        section = ProcessInfo.processInfo.environment["NOVRIN_SECTION"] ?? section
        #endif
    }
}

struct RootView: View {
    let tool: LaunchTool
    @Bindable var navigation: Navigation
    private let sections = [
        AppSection("home", "Launch", emblem: .launch, palette: .blue),
        AppSection("actions", "Quick actions", emblem: .actions, palette: .orange),
        AppSection("settings", "Settings", emblem: .settings, palette: .indigo, atBottom: true),
    ]

    var body: some View {
        Shell(sections, current: $navigation.section) { id in
            VStack(spacing: 10) {
                if let problem = tool.store.problem {
                    HStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tone.warning).accessibilityHidden(true)
                        Text(problem).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Dismiss") { tool.store.problem = nil }.buttonStyle(.chip)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8).background(.white.opacity(0.1), in: .rect(cornerRadius: 12)).padding(.trailing, 8)
                }
                switch id {
                case "actions": ActionsPage(store: tool.store)
                case "settings": SettingsPage(tool: tool)
                default: home
                }
            }
        }
    }

    private var home: some View {
        VStack(spacing: 0) {
            IntroPage(.launch, title: "Launch", tagline: "Open anything on your Mac from one search box.", features: [
                "Apps, files and system settings", "Sums and unit conversions", "Your own quick actions", "Nothing is sent while you type",
            ]) {
                Text(tool.shortcutWorks ? "Press \(tool.store.settings.shortcut.label) in any app to open it." : "\(tool.store.settings.shortcut.label) is taken by another app. Choose another shortcut in Settings.")
                    .font(.system(size: 14)).foregroundStyle(tool.shortcutWorks ? Tone.secondary : Tone.warning)
            }
            GoButton("Open") { tool.openPanel() }.padding(.bottom, 18)
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let navigation = Navigation()
    private let tool = LaunchTool(folder: AppFolder(app: "Novrin Launch"))
    private var status: NSStatusItem?
    private lazy var window: NSWindow = {
        let w = AppWindow.make(title: "Novrin Launch", content: RootView(tool: tool, navigation: navigation))
        w.delegate = self
        return w
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(app: "Novrin Launch")
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "paperplane.fill", accessibilityDescription: "Novrin Launch")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item
        tool.start()
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin || tool.store.problem != nil || !tool.shortcutWorks { showWindow() }
        #if DEBUG
        Snapshot.runIfAsked(tool: tool, window: window)
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return false }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }

    /// The Dock icon is there while the window is, as in Memory Guard.
    @objc private func showWindow() {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector) { menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self }
        add("Search (\(tool.store.settings.shortcut.label))", #selector(openPanel))
        menu.addItem(.separator())
        add("Open Novrin Launch", #selector(showWindow))
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func openPanel() { tool.openPanel() }
}

#if DEBUG
/// `NOVRIN_SNAPSHOT=out.png` draws the window, or with `NOVRIN_QUERY` the search panel, to a file and quits.
@MainActor enum Snapshot {
    static func runIfAsked(tool: LaunchTool, window: NSWindow) {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["NOVRIN_SNAPSHOT"] else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            var view = window.contentView
            if let query = environment["NOVRIN_QUERY"] {
                let v = NSHostingView(rootView: LaunchPanelView(model: tool.model))
                let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500), styleMask: .borderless, backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false
                w.contentView = v
                tool.model.query = query
                view = v
            }
            try? await Task.sleep(for: .seconds(1))
            if let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            exit(0)
        }
    }
}
#endif

IconExport.runIfAsked(emblem: .launch, palette: .blue)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()
