import AppKit
import LaunchCore
import NovrinKit
import NovrinUI
import SwiftUI

struct SettingsPage: View {
    let tool: LaunchTool
    @State private var atLogin = LoginItem.isOn
    @State private var loginProblem: String?
    @State private var askForget = false

    private var store: LaunchStore { tool.store }
    private func setting<T>(_ path: WritableKeyPath<LaunchSettings, T>) -> Binding<T> {
        Binding { store.settings[keyPath: path] } set: { new in store.update { $0[keyPath: path] = new } }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PageHead("Settings").padding(.bottom, 8)
                Card("General", emblem: .launch) {
                    SettingRow("Shortcut", note: tool.shortcutWorks ? "Opens Launch from any app." : "Another app is using this shortcut. Choose a different one.") {
                        ShortcutField(store.settings.shortcut, change: tool.changeShortcut)
                    }
                    .padding(.trailing, 90)
                    SettingRow("Open at login", note: loginProblem ?? "The shortcut only works while Launch is running.") {
                        Toggle("Open at login", isOn: Binding(get: { atLogin }, set: setLogin)).toggleStyle(.switch).labelsHidden()
                    }
                }
                Card("Searching") {
                    SettingRow("Find files", note: "By name, in your home folder. Uses the index macOS already keeps.") {
                        Toggle("Find files", isOn: setting(\.findFiles)).toggleStyle(.switch).labelsHidden()
                    }
                    SettingRow("Search the web with", note: "Only when you choose the web search row. Nothing is sent while you type.") {
                        Picker("Search the web with", selection: setting(\.engine)) { ForEach(SearchEngine.allCases, id: \.self) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
                    }
                }
                Card("Learning") {
                    SettingRow("Put what I open often first", note: "Remembers what you open and what you typed to find it, on this Mac only.") {
                        Toggle("Put what I open often first", isOn: setting(\.learn)).toggleStyle(.switch).labelsHidden()
                    }
                    Button("Forget what I opened…") { askForget = true }.buttonStyle(.chip).disabled(store.usage.isEmpty)
                }
            }
            .frame(maxWidth: 680).padding(.horizontal, 40).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
        .confirmationDialog("Forget what you opened?", isPresented: $askForget) {
            Button("Forget", role: .destructive) { store.forgetAll() }
        } message: { Text("Launch starts learning again from nothing. Your quick actions stay.") }
        .onAppear { atLogin = LoginItem.isOn }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in atLogin = LoginItem.isOn }
    }

    private func setLogin(_ on: Bool) {
        loginProblem = nil
        do { try LoginItem.set(on) } catch { loginProblem = "macOS did not accept this: \(error.localizedDescription)" }
        if on, LoginItem.needsApproval { loginProblem = "Allow Novrin Launch in Login Items to finish."; LoginItem.openSettings() }
        atLogin = LoginItem.isOn
    }
}
