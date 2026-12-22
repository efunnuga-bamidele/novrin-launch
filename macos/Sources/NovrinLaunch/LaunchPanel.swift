import AppKit
import LaunchCore
import NovrinUI
import SwiftUI

/// The search box the shortcut opens. It takes the keyboard without making Launch the active app.
@MainActor final class LaunchPanelController: NSObject, NSWindowDelegate {
    private let tool: LaunchTool
    private let panel: KeyPanel
    private var model: LaunchModel { tool.model }

    init(tool: LaunchTool) {
        self.tool = tool
        panel = KeyPanel(title: "Launch", size: NSSize(width: 640, height: 500))
        super.init()
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: LaunchPanelView(model: tool.model))
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
    }

    func toggle() { panel.isVisible ? hide() : show() }

    func show() {
        tool.refreshCatalog()
        model.open()
        panel.showOnScreenWithMouse(raised: 0.1)
    }

    func hide() {
        model.close()
        panel.orderOut(nil)
    }
    func windowDidResignKey(_ notification: Notification) { hide() }

    private func handle(_ event: NSEvent) -> Bool {
        switch (event.keyCode, event.plainModifiers) {
        case (53, []): model.query.isEmpty ? hide() : (model.query = "")
        case (125, []): model.move(1)
        case (126, []): model.move(-1)
        case (36, []), (76, []): model.openSelected()
        case (36, .command), (76, .command): model.openSelected(inFinder: true)
        case (_, .command):
            guard let n = event.digit else { return false }
            if model.rows.indices.contains(n - 1) { model.choose(model.rows[n - 1]) }
        default: return false
        }
        return true
    }

    #if DEBUG
    var view: NSView? { panel.contentView }
    #endif
}

struct LaunchPanelView: View {
    @Bindable var model: LaunchModel
    @FocusState private var typing: Bool

    var body: some View {
        let rows = model.rows, selected = model.selected?.id
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 19)).foregroundStyle(Tone.secondary).accessibilityHidden(true)
                TextField("Open anything, or type a sum", text: $model.query).textFieldStyle(.plain).font(.system(size: 22, weight: .light)).focused($typing).autocorrectionDisabled()
            }
            .padding(.horizontal, 20).frame(height: 64)
            Divider().overlay(.white.opacity(0.12))
            if rows.isEmpty { empty } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            if model.query.isEmpty { Text("You open these most").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tone.secondary).padding(.horizontal, 12).padding(.vertical, 4) }
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in line(row, index: index, on: row.id == selected) }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selection) { if let id = model.selected?.id { scroll.scrollTo(id) } }
                    .onChange(of: model.query) { if let id = model.rows.first?.id { scroll.scrollTo(id, anchor: .top) } }
                }
            }
            Divider().overlay(.white.opacity(0.12))
            Text(model.message ?? "↩ open   ⌘↩ show in Finder   ⌘1–9 pick   ⎋ close")
                .font(.system(size: 12, weight: model.message == nil ? .regular : .semibold))
                .foregroundStyle(model.message == nil ? Tone.secondary : Tone.failure)
                .lineLimit(1).frame(maxWidth: .infinity).frame(height: 36).padding(.horizontal, 12)
        }
        .foregroundStyle(.white)
        .frame(width: 640, height: 500)
        .background(Backdrop(.blue))
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.18)))
        .environment(\.colorScheme, .dark)
        .onAppear { typing = true }
        .onChange(of: model.opened) { typing = true }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            EmblemView(.launch).frame(width: 96)
            Text("Apps, files, settings and sums").font(.system(size: 16, weight: .medium))
            Text("Try “wifi”, “15% of 80”, “10 km in miles” or “yt lofi”.").font(.system(size: 13)).foregroundStyle(Tone.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func line(_ row: Row, index: Int, on: Bool) -> some View {
        Button { model.choose(row, inFinder: NSEvent.modifierFlags.contains(.command)) } label: {
            HStack(spacing: 12) {
                RowPicture(picture: row.picture).frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title).font(.system(size: row.id == "answer" ? 19 : 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Text(row.detail).font(.system(size: 11)).foregroundStyle(Tone.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 4)
                if index < 9 { Text("⌘\(index + 1)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Tone.tertiary).accessibilityHidden(true) }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(on ? 0.18 : 0), in: .rect(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(on ? 0.2 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct RowPicture: View {
    let picture: RowImage
    var body: some View {
        switch picture {
        case .file(let path): Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().accessibilityHidden(true)
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 15, weight: .medium)).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.primary.opacity(0.12), in: .rect(cornerRadius: 9)).accessibilityHidden(true)
        }
    }
}
