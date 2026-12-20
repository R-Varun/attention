import AppKit
import ServiceManagement

extension Attention: NSMenuDelegate {
    func makeMenus() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = Brand.standardMark
        status.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu

        let main = NSMenu()
        func section(_ name: String) -> NSMenu {
            let section = NSMenu(title: name)
            main.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = section
            return section
        }
        let app = section("Attention")
        app.addItem(
            withTitle: "About Attention", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        if !sample {
            app.delegate = self
            app.addItem(.separator())
            addLoginItem(to: app)
            addConnection(to: app)
        }
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Attention", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h"
        )
        .keyEquivalentModifierMask = [.command, .option]
        app.addItem(
            withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Attention", action: #selector(quit), keyEquivalent: "q").target = self

        let file = section("File")
        file.addItem(withTitle: "New note", action: #selector(create), keyEquivalent: "n").target = self
        file.addItem(withTitle: "Find notes", action: #selector(find), keyEquivalent: "f").target = self
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = section("Edit")
        for (name, key, selector) in [
            ("Undo", "z", "undo:"), ("Redo", "Z", "redo:"), ("Cut", "x", "cut:"),
            ("Copy", "c", "copy:"), ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        let window = section("Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let minimize = window.addItem(
            withTitle: "Minimize All Notes", action: #selector(minimizeNotes), keyEquivalent: "m")
        minimize.target = self
        minimize.keyEquivalentModifierMask = [.option, .command]
        addArrangement(to: window)
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(
            withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window
        NSApp.mainMenu = main
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        addNoteActions(to: menu, shortcuts: false)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === NSApp.mainMenu?.items.first?.submenu {
            if let choices = menu.item(withTitle: "MCP access")?.submenu {
                updateConnection(choices)
            }
            if let item = menu.items.first(where: { $0.action == #selector(toggleLogin) }) {
                updateLoginItem(item)
            }
            return
        }
        menu.removeAllItems()
        addNoteActions(to: menu, shortcuts: true)
        if model.shortcutIssue {
            menu.addItem(withTitle: "A shortcut is in use by another app", action: nil, keyEquivalent: "")
        }
        if !sample {
            menu.addItem(.separator())
            addLoginItem(to: menu)
            addConnection(to: menu)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Attention", action: #selector(quit), keyEquivalent: "").target = self
    }

    private func addNoteActions(to menu: NSMenu, shortcuts: Bool) {
        func item(_ title: String, _ action: Selector, _ shortcut: Shortcut? = nil) {
            let binding = shortcuts ? shortcut?.binding : nil
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: binding?.key ?? "")
            item.target = self
            if let binding {
                item.keyEquivalentModifierMask = binding.control ? [.control, .command, .option] : [.command, .option]
            }
        }
        item("New note", #selector(create), .create)
        item("Find notes", #selector(find), .find)
        addArrangement(to: menu)
        if model.reviewCount > 0 { item("Review older notes (\(model.reviewCount))", #selector(review)) }
        if model.canToggleClickThrough {
            item(model.clickThrough ? "Edit notes again" : "Click through notes", #selector(clickThrough), .clickThrough)
            menu.items.last?.toolTip = model.clickThrough
                ? "Restore the controls on every note."
                : "Keep titles and timers visible while clicks go to the app underneath."
        }
        item(model.hidden ? "Show notes" : "Hide notes", #selector(hideNotes), .hide)
    }

    private func addArrangement(to menu: NSMenu) {
        let item = menu.addItem(withTitle: "Arrange notes", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)
        item.submenu = ArrangeSubmenu(model: model)
    }

    @objc private func minimizeNotes() { arrange(.minimize) }

    private func addConnection(to menu: NSMenu) {
        let choices = NSMenu()
        for (tag, label) in ["Off", "Selected notes", "All personal notes"].enumerated() {
            let item = choices.addItem(withTitle: label, action: #selector(setConnection(_:)), keyEquivalent: "")
            item.target = self
            item.tag = tag
        }
        choices.items.last?.toolTip =
            "Local clients can read and edit existing and new personal notes unless marked private."
        updateConnection(choices)
        menu.addItem(withTitle: "MCP access", action: nil, keyEquivalent: "").submenu = choices
    }

    private func updateConnection(_ menu: NSMenu) {
        let selected = model.connected ? (model.access.allPersonal ? 2 : 1) : 0
        for item in menu.items { item.state = item.tag == selected ? .on : .off }
    }

    private func addLoginItem(to menu: NSMenu) {
        let item = menu.addItem(withTitle: "", action: #selector(toggleLogin), keyEquivalent: "")
        item.target = self
        updateLoginItem(item)
    }

    private func updateLoginItem(_ item: NSMenuItem) {
        let status = SMAppService.mainApp.status
        item.title = status == .requiresApproval ? "Approve in Login Items…" : "Open at Login"
        item.state = status == .enabled ? .on : status == .requiresApproval ? .mixed : .off
    }

    @objc private func toggleLogin() {
        guard !sample else { return }
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Open at Login"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "Open Login Items")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}
