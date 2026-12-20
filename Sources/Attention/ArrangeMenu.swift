import AppKit
import NoteCore
import SwiftUI

/// The same command set is available from the menu bar, Dock, library and notes.
@MainActor
struct ArrangeOptions {
    let model: Notebook
    var source: UUID?
    var groups: [[GroupCommand]] {
        let open = model.openNotes
        var folds: [GroupCommand] = [.fold, .expand]
        if open.count > 1 && (source != nil || model.book.currentEffortID != nil) { folds.insert(.focus, at: 0) }
        var dock: [GroupCommand] = []
        if !model.hidden {
            if open.count > model.desktop.minimized.count { dock.append(.minimize) }
            if !model.desktop.minimized.isEmpty { dock.append(.unminimize) }
        }
        var result: [[GroupCommand]] = [
            [.tile(.left), .tile(.right), .keepTopClear],
            NoteSort.allCases.map(GroupCommand.sort),
            folds, dock,
        ]
        if model.desktop.tiled { result.append([.restore]) }
        return result.filter { !$0.isEmpty }
    }

    func checked(_ command: GroupCommand) -> Bool {
        switch command {
        case .sort(let order): model.desktop.settings.order == order
        case .tile(let corner): model.desktop.settings.corner == corner
        case .keepTopClear: model.desktop.settings.keepTopClear == true
        default: false
        }
    }

    func label(_ command: GroupCommand) -> String {
        if command == .focus && source == nil { return "Fold all except current" }
        return command.title
    }
}

struct ArrangeMenu: View {
    let model: Notebook
    var source: UUID?
    var body: some View {
        let options = ArrangeOptions(model: model, source: source)
        Menu("Arrange notes", systemImage: "square.grid.2x2") {
            let groups = options.groups
            ForEach(groups.indices, id: \.self) { index in
                if index == 1 {
                    Menu("Sort by", systemImage: "arrow.up.arrow.down") {
                        commands(groups[index], options: options)
                    }
                } else {
                    if index > 1 { Divider() }
                    commands(groups[index], options: options)
                }
            }
        }
        .disabled(model.openNotes.isEmpty || model.locked)
    }

    private func commands(_ group: [GroupCommand], options: ArrangeOptions) -> some View {
        ForEach(group, id: \.title) { command in
            Button(options.label(command), systemImage: options.checked(command) ? "checkmark" : command.symbol) {
                model.desktop.perform(command, source)
            }
        }
    }
}

@MainActor
final class ArrangeSubmenu: NSMenu, NSMenuDelegate {
    private let model: Notebook
    init(model: Notebook) {
        self.model = model
        super.init(title: "Arrange notes")
        delegate = self
        autoenablesItems = false
    }
    required init(coder: NSCoder) { fatalError("Menus are built in code.") }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        let options = ArrangeOptions(model: model)
        for (index, group) in options.groups.enumerated() {
            let destination: NSMenu
            if index == 1 {
                destination = NSMenu(title: "Sort by")
                destination.autoenablesItems = false
                let parent = addItem(withTitle: "Sort by", action: nil, keyEquivalent: "")
                parent.image = NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: nil)
                parent.submenu = destination
            } else {
                if index > 1 { addItem(.separator()) }
                destination = self
            }
            for command in group {
                let item = destination.addItem(
                    withTitle: options.label(command), action: #selector(run(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = command
                item.isEnabled = !model.openNotes.isEmpty && !model.locked
                item.state = options.checked(command) ? .on : .off
                if index != 1 {
                    item.image = NSImage(systemSymbolName: command.symbol, accessibilityDescription: nil)
                }
            }
        }
        if !model.desktop.overflow.isEmpty {
            addItem(.separator())
            let item = addItem(
                withTitle: "\(model.desktop.overflow.count) more in library…", action: #selector(openLibrary),
                keyEquivalent: "")
            item.target = self
        }
    }

    @objc private func run(_ sender: NSMenuItem) {
        if let command = sender.representedObject as? GroupCommand { model.desktop.perform(command, nil) }
    }

    @objc private func openLibrary() { model.find(.open) }
}
