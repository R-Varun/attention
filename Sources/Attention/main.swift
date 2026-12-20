import AppKit
import NoteCore
import SwiftUI

@MainActor final class Attention: NSObject, NSApplicationDelegate {
    let model: Notebook
    var status: NSStatusItem!
    private var panels: [UUID: PanelController] = [:]
    private var library: NSWindow?
    private var keys: Shortcuts?
    private var timer: Timer?
    private var monitor: Any?
    private var cardHost: CardHost?
    let sample = CommandLine.arguments.contains("--sample")

    private let lease: BookLease?
    private var isSleeping = false
    private var notesVisible: Bool { !model.hidden && !NSApp.isHidden && !isSleeping }

    init(lease: BookLease?) {
        self.lease = lease
        let url = URL.applicationSupportDirectory.appending(path: "Attention/notes.json")
        model = sample ? Notebook(url: nil, sample: Samples.book()) : Notebook(url: url)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !sample {
            model.restoreVisibility(using: .standard)
            model.restoreAccess(using: .standard)
            model.desktop.load(.standard)
        }
        if sample {
            if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
            if CommandLine.arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        }
        makeMenus()
        model.desktop.perform = { [weak self] action, source in self?.arrange(action, source: source) }
        model.desktop.detach = { [weak self] in self?.detachGrid() }
        model.scheduleChanged = { [weak self] in self?.refreshSchedule() }
        model.changed = { [weak self] in self?.sync() }
        model.showNote = { [weak self] id in
            self?.library?.orderOut(nil)
            guard let self, let panel = panels[id]?.panel else { return }
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            if panel.isMiniaturized { panel.deminiaturize(nil) }
            if model.requestedEditor == id { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        }
        model.fit = { [weak self] id, height in
            guard let self, let controller = panels[id] else { return }
            let old = controller.preferredHeight
            controller.fit(height)
            if model.desktop.tiled && (height == nil || old != controller.preferredHeight) { sync() }
        }
        model.centerNote = { [weak self] id in
            self?.detachGrid()
            self?.panels[id]?.recover(center: true)
        }
        model.showLibrary = { [weak self] in self?.openLibrary() }
        if sample, CommandLine.arguments.contains("--preview"),
            let index = CommandLine.arguments.firstIndex(of: "--sample-port"),
            let value = CommandLine.arguments.dropFirst(index + 1).first, let token = UUID(uuidString: value)
        {
            model.access.allPersonal = CommandLine.arguments.contains("--all-personal")
            connect(sample: token)
        } else if !sample && UserDefaults.standard.bool(forKey: "localMCP") {
            connect()
        }
        if !sample {
            keys = Shortcuts { [weak self] shortcut in
                switch shortcut {
                case .create: self?.create()
                case .find: self?.find()
                case .hide: self?.hideNotes()
                case .clickThrough: self?.clickThrough()
                }
            }
            model.shortcutIssue = keys?.register() != true
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers
            if modifiers == [.command, .option], key == "m" {
                MainActor.assumeIsolated { self?.arrange(.minimize) }
                return nil
            }
            guard modifiers == .command else { return event }
            let handled = MainActor.assumeIsolated {
                guard let self else { return false }
                switch key {
                case "n": self.create()
                case "f": self.find()
                case "m" where event.window is StickyPanel: event.window?.miniaturize(nil)
                case "w" where self.library?.isKeyWindow == true: self.library?.performClose(nil)
                default: return false
                }
                return true
            }
            return handled ? nil : event
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(updateTime),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(goingToSleep),
            name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(updateTime), name: .NSSystemClockDidChange, object: nil)
        updateTime()
        sync()
        if model.locked {
            model.find()
        } else if model.book.notes.isEmpty && !model.hidden {
            model.newNote(typing: false)
        } else if sample {
            runSampleIfRequested()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if model.clickThrough { model.toggleClickThrough() }
        if model.hidden {
            model.toggleHidden()
            model.tick(allowSound: false)
        }
        if let library, library.isMiniaturized {
            library.deminiaturize(nil)
            library.makeKeyAndOrderFront(nil)
            return false
        }
        if model.openNotes.isEmpty {
            model.find()
        } else {
            for controller in panels.values {
                if controller.panel.isMiniaturized { controller.panel.deminiaturize(nil) }
                if !model.desktop.overflow.contains(controller.id) { controller.panel.orderFrontRegardless() }
            }
        }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidResignActive(_ notification: Notification) {
        model.flush()
        library?.level = .normal
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        library?.level = .floating
    }

    func applicationDidHide(_ notification: Notification) {
        model.flush()
        refreshSchedule()
    }

    func applicationDidUnhide(_ notification: Notification) {
        model.tick(allowSound: false)
        sync()
    }

    func applicationWillTerminate(_ notification: Notification) {
        cardHost?.stop()
        timer?.invalidate()
        keys?.unregister()
        if let monitor { NSEvent.removeMonitor(monitor) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        if let status { NSStatusBar.system.removeStatusItem(status) }
    }

    @objc private func goingToSleep() {
        isSleeping = true
        timer?.invalidate()
        timer = nil
        model.flush()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.flush() { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Some changes haven’t been saved."
        alert.addButton(withTitle: "Keep editing")
        alert.addButton(withTitle: "Quit without saving")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    func arrange(_ command: GroupCommand, source: UUID? = nil) {
        guard !model.locked, !model.openNotes.isEmpty else { return }
        if command == .minimize {
            for p in panels.values where p.panel.isVisible && !p.panel.isMiniaturized {
                p.panel.miniaturize(nil)
            }
            return
        }
        if command == .unminimize {
            guard !model.hidden else { return }
            for p in panels.values where p.panel.isMiniaturized { p.panel.deminiaturize(nil) }
            sync()
            return
        }
        let screen = source.flatMap { panels[$0]?.panel.screen } ?? NSScreen.underPointer
        model.desktop.apply(command, model: model, display: screen?.attentionID, source: source)
        sync()
        model.flush()
    }

    private func detachGrid() {
        guard model.desktop.tiled else { return }
        for controller in panels.values { controller.keepTileAsPlacement() }
        model.desktop.reset()
        sync()
    }

    func sync() {
        let visible = model.openNotes
        for id in Array(panels.keys) where !visible.contains(where: { $0.id == id }) {
            panels.removeValue(forKey: id)?.panel.orderOut(nil)
            model.desktop.minimized.remove(id)
            model.advance.removeValue(forKey: id)
        }
        let screen =
            NSScreen.screens.first { $0.attentionID == model.desktop.settings.display } ?? NSScreen.main
            ?? NSScreen.screens.first
        let plan = model.desktop.plan(
            notes: visible, current: model.book.currentEffortID,
            in: screen?.visibleFrame ?? .zero
        ) { note in
            if note.fitHeight == false { return note.placement?.height ?? 207 }
            return self.panels[note.id]?.preferredHeight ?? note.placement?.height ?? 207
        }
        for note in visible {
            if panels[note.id] == nil {
                let occupied = panels.values.map { $0.panel.frame }
                panels[note.id] = PanelController(
                    note, model: model, occupied: occupied, preview: sample && CommandLine.arguments.contains("--preview"))
            }
            guard let controller = panels[note.id] else { continue }
            controller.sync(note, tile: plan.frames[note.id])
            if controller.panel.isMiniaturized { continue }
            if model.hidden || plan.overflow.contains(note.id) {
                controller.panel.orderOut(nil)
            } else if notesVisible && !controller.panel.isVisible {
                controller.panel.orderFrontRegardless()
            }
        }
        refreshSchedule()
    }

    func refreshSchedule() {
        guard status != nil, !isSleeping else { return }
        updateStatus()
        let now = Date()
        let timerVisible =
            model.book.session.map {
                !model.desktop.minimized.contains($0.noteID) && !model.desktop.overflow.contains($0.noteID)
            } ?? false
        let date = WakeSchedule.next(in: model.book, after: model.now, displayingNotes: notesVisible && timerVisible)
        if let timer, timer.isValid, timer.fireDate == date { return }
        timer?.invalidate()
        timer = nil
        guard let date else { return }
        let fire = max(now.addingTimeInterval(0.01), date)
        let next = Timer(
            fireAt: fire, interval: 0, target: self, selector: #selector(updateTime), userInfo: nil, repeats: false)
        next.tolerance = min(0.25, fire.timeIntervalSince(now) * 0.05)
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    @objc private func updateTime() {
        let waking = isSleeping
        isSleeping = false
        model.tick(allowSound: !waking && notesVisible)
        refreshSchedule()
    }

    private func updateStatus() {
        let mark = model.clickThrough ? Brand.passiveMark : Brand.standardMark
        if status.button?.image !== mark { status.button?.image = mark }
        let title = model.reviewCount > 0 ? " \(model.reviewCount)" : ""
        if status.button?.title != title { status.button?.title = title }
        if model.clickThrough {
            status.button?.toolTip = "Attention · Click the Dock icon to edit notes again."
            return
        }
        let overflow = model.desktop.overflow.count
        status.button?.toolTip =
            overflow > 0
            ? "Attention · \(overflow) more in the library"
            : model.reviewCount > 0 ? "Attention · \(model.reviewCount) to review" : "Attention"
    }

    @objc private func displaysChanged() {
        if model.desktop.tiled { sync() } else { for controller in panels.values { controller.recover() } }
    }
    @objc func create() { model.newNote() }
    @objc func find() { model.find() }
    @objc func clickThrough() { model.toggleClickThrough() }
    @objc func hideNotes() {
        library?.orderOut(nil)
        model.toggleHidden()
        if !model.hidden {
            model.tick(allowSound: false)
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            if model.openNotes.isEmpty { model.find() }
        }
    }
    @objc func review() { model.find(.review) }
    @objc func setConnection(_ sender: NSMenuItem) {
        guard !sample else { return }
        if sender.tag == 0 {
            cardHost?.stop()
            self.cardHost = nil
            model.connected = false
        } else {
            model.access.allPersonal = sender.tag == 2
            if cardHost == nil { connect() }
        }
        UserDefaults.standard.set(model.connected, forKey: "localMCP")
    }

    private func connect(sample token: UUID? = nil) {
        do {
            cardHost = try CardHost(sample: token, handle: model.receive)
            model.connected = true
        } catch {
            if !sample {
                let alert = NSAlert()
                alert.messageText = "Couldn’t connect to local MCP clients"
                alert.informativeText =
                    "You can still use your notes. Check MCP access in the Attention menu."
                alert.runModal()
            }
        }
    }
    @objc func quit() { NSApp.terminate(nil) }

    private func openLibrary() {
        if library == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 740, height: 475),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = sample ? "Attention · Sample data" : "Attention"
            window.titlebarAppearsTransparent = true
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.minSize = NSSize(width: 660, height: 375)
            window.contentView = NSHostingView(rootView: Library(model: model))
            window.center()
            library = window
        }
        if library?.isMiniaturized == true { library?.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        library?.makeKeyAndOrderFront(nil)
    }

    private func runSampleIfRequested() {
        if CommandLine.arguments.contains("--preview"), let frame = NSScreen.screens.first?.frame {
            panels.values.first?.panel.setFrameTopLeftPoint(NSPoint(x: frame.midX - 176, y: frame.midY + 127))
        } else if CommandLine.arguments.contains("--library") {
            model.find()
        }
        if CommandLine.arguments.contains("--long"), let note = model.openNotes.first {
            model.edit(note.id) { value in
                value.title = "Which changes should go into the release before tomorrow’s support shift?"
                value.detail = String(repeating: "Check the mobile results first. ", count: 6)
                value.steps += (1...12).map { Step("Review response number \($0)") }
            }
        }
    }
}

let application = NSApplication.shared
let lease: BookLease?
do {
    lease =
        CommandLine.arguments.contains("--sample")
        ? nil
        : try BookLease(for: URL.applicationSupportDirectory.appending(path: "Attention/notes.json"))
} catch BookLease.Failure.alreadyOpen {
    // The OS normally relaunches the existing instance. This covers a second executable too.
    exit(EXIT_SUCCESS)
} catch {
    let alert = NSAlert()
    alert.messageText = "Couldn’t open Attention’s data folder"
    alert.informativeText = error.localizedDescription
    alert.runModal()
    exit(EXIT_FAILURE)
}
let delegate = Attention(lease: lease)
application.delegate = delegate
application.run()
