import AppKit
import LaunchCore
import NovrinUI
import SwiftUI

/// The user's quick actions: a list, and a form to add or change one.
struct ActionsPage: View {
    let store: LaunchStore
    @State private var editing: QuickAction?
    @State private var deleting: QuickAction?

    var body: some View {
        PaperPanel {
            VStack(spacing: 0) {
                HStack {
                    Text("Quick actions").font(.system(size: 14, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Add an action") { editing = QuickAction() }.buttonStyle(PaperButton())
                }
                .padding(.horizontal, 16).frame(height: 52)
                rule
                if store.actions.isEmpty {
                    VStack(spacing: 8) {
                        Text("No quick actions yet").font(.system(size: 15, weight: .semibold))
                        Text("Give a website, a file or an Apple Shortcut its own keyword.").foregroundStyle(Tone.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView { LazyVStack(spacing: 0) { ForEach(store.actions) { line($0) } }.padding(12) }
                }
                rule
                Text("Type the keyword in Launch. With YouTube, “yt lofi” searches for lofi.").font(.system(size: 13)).foregroundStyle(Tone.inkSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).frame(height: 48)
            }
        }
        .padding([.trailing, .bottom], 8)
        .sheet(item: $editing) { ActionForm(store: store, action: $0) }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting) { a in
            Button("Delete", role: .destructive) { store.delete(a.id) }
        }
    }

    private var rule: some View { Rectangle().fill(Tone.rule).frame(height: 1) }

    private func line(_ a: QuickAction) -> some View {
        HStack(spacing: 12) {
            RowPicture(picture: a.picture).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).font(.system(size: 13, weight: .semibold))
                Text(a.value).font(.system(size: 11)).foregroundStyle(Tone.inkSecondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if !a.keyword.isEmpty { Text(a.keyword).font(.system(size: 12, weight: .semibold, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4).background(Palette.orange.main.opacity(0.16), in: .rect(cornerRadius: 7)).accessibilityLabel("Keyword \(a.keyword)") }
            icon("pencil", "Change \(a.name)") { editing = a }
            icon("trash", "Delete \(a.name)") { deleting = a }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
    }

    private func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

struct ActionForm: View {
    let store: LaunchStore
    @State var action: QuickAction
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.actions.contains { $0.id == action.id } ? "Change the action" : "New action").font(.system(size: 18, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Picker("Opens", selection: Binding { action.kind } set: { if $0 != action.kind { action.kind = $0; action.value = ""; problem = nil } }) {
                Text("A web address").tag(QuickAction.Kind.web)
                Text("A file, folder or app").tag(QuickAction.Kind.item)
                Text("An Apple Shortcut").tag(QuickAction.Kind.shortcut)
            }
            .pickerStyle(.segmented).labelsHidden().accessibilityLabel("What it opens")
            field("Name", "YouTube", $action.name)
            field("Keyword", action.takesWords ? "yt" : "Optional", $action.keyword)
            switch action.kind {
            case .web:
                field("Address", "https://example.com/search?q={query}", $action.value, note: "Put {query} where your search words should go.")
            case .item:
                HStack {
                    Text(action.value.isEmpty ? "Nothing chosen" : (action.value as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Choose…", action: choose)
                }
            case .shortcut:
                field("Shortcut’s name", "Exactly as in the Shortcuts app", $action.value)
            }
            if let problem { Text(problem).font(.system(size: 13, weight: .medium)).foregroundStyle(Color(hex: 0xB3261E)) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { if let why = store.save(action) { problem = why } else { dismiss() } }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 480)
        .foregroundStyle(Tone.ink).background(Tone.paper).environment(\.colorScheme, .light)
    }

    private func field(_ title: String, _ hint: String, _ text: Binding<String>, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            TextField(title, text: text, prompt: Text(hint)).textFieldStyle(.roundedBorder).labelsHidden().accessibilityLabel(title)
            if let note { Text(note).font(.system(size: 11)).foregroundStyle(Tone.inkSecondary) }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        action.value = url.path
        if action.name.isEmpty { action.name = FileManager.default.displayName(atPath: url.path) }
    }
}
