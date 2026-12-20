import AppKit
import NoteCore
import Testing

@testable import Attention

@MainActor
struct LifecycleTests {
    @Test func hideSurvivesRelaunchAndExplicitCaptureRevealsNotes() throws {
        let name = "test.attention.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = Notebook(url: nil)
        first.restoreVisibility(using: defaults)
        #expect(!first.hidden)
        first.toggleHidden()
        let next = Notebook(url: nil)
        next.restoreVisibility(using: defaults)
        #expect(next.hidden && next.requestedEditor == nil)
        next.newNote()
        #expect(!next.hidden && next.requestedEditor != nil)
        #expect(!defaults.bool(forKey: "notesHidden"))
    }

    @Test func immediateQuitAndReopenKeepTheLastEditAndPausedTimer() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "notes.json")
        let lease = try BookLease(for: url)
        try withExtendedLifetime(lease) {
            let model = Notebook(url: url)
            model.newNote()
            let id = try #require(model.openNotes.first?.id)
            model.edit(id) { $0.title = "Review" }
            model.start(id)
            model.pauseOrResume()
            model.edit(id) { $0.detail = "Last keystroke" }
            #expect(model.flush())
            let restarted = Notebook(url: url)
            restarted.tick(.now.addingTimeInterval(7200), allowSound: false)
            #expect(restarted.note(id)?.detail == "Last keystroke")
            #expect(restarted.book.session?.pausedSeconds == model.book.session?.pausedSeconds)
            #expect(restarted.book.session?.pausedSeconds != nil)
            #expect(restarted.requestedEditor == nil)
        }
    }

    @Test func sameScreenPointExpandsAndFoldsWithoutChangingThePin() throws {
        _ = NSApplication.shared
        let model = Notebook(url: nil, sample: Samples.book())
        let note = try #require(model.openNotes.first)
        let controller = PanelController(note, model: model, occupied: [], preview: true)
        let panel = controller.panel
        model.changed = { [weak controller, weak model] in
            if let live = model?.note(note.id) { controller?.sync(live) }
        }
        // SwiftUI needs an ordered window to dispatch button events. Keep this
        // sample invisible and send events directly, without moving the cursor.
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        let toggle = NSPoint(x: panel.frame.minX + 25.5, y: panel.frame.maxY - 23)
        let pin = NSPoint(x: toggle.x + 30, y: toggle.y)
        func click(_ point: NSPoint) throws {
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
            panel.contentView?.layoutSubtreeIfNeeded()
            let location = panel.convertPoint(fromScreen: point)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: type, location: location, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                panel.sendEvent(event)
            }
        }
        model.toggleFold(note.id)
        for pinned in [true, false] {
            try click(toggle)
            #expect(model.note(note.id)?.folded == false)
            #expect(model.note(note.id)?.pinned == pinned)
            try click(toggle)
            #expect(model.note(note.id)?.folded == true)
            #expect(model.note(note.id)?.pinned == pinned)
            if pinned {
                try click(toggle)
                try click(pin)
                #expect(model.note(note.id)?.pinned == false)
                #expect(model.note(note.id)?.folded == false)
                try click(toggle)
            }
        }
    }

    @Test func clickThroughLeavesFramesPinsFoldsAndTimersIntact() throws {
        _ = NSApplication.shared
        let model = Notebook(url: nil, sample: Samples.book())
        let note = try #require(model.openNotes.first)
        model.start(note.id)
        let controller = PanelController(note, model: model, occupied: [])
        let panel = controller.panel
        model.changed = { [weak controller, weak model] in
            if let note = model?.note(note.id) { controller?.sync(note) }
        }
        let before = model.book
        let frame = panel.frame
        #expect(!panel.ignoresMouseEvents && panel.canBecomeKey && panel.hasShadow)
        model.toggleClickThrough()
        #expect(model.clickThrough && !model.hidden)
        #expect(panel.ignoresMouseEvents && !panel.canBecomeKey && !panel.hasShadow)
        #expect(panel.frame == frame && panel.level == .floating)
        #expect(model.book == before)
        model.toggleClickThrough()
        #expect(!panel.ignoresMouseEvents && panel.canBecomeKey && panel.hasShadow)
        #expect(panel.frame == frame && model.book == before)
    }

    @Test func appKitRoutesTheSameClickBelowTheTitleAndBodyOnlyDuringClickThrough() throws {
        _ = NSApplication.shared
        let model = Notebook(url: nil, sample: Samples.book())
        let note = try #require(model.openNotes.first)
        let controller = PanelController(note, model: model, occupied: [])
        let sticky = controller.panel
        // Keep the test behind the desktop on a shared Mac. On a disposable
        // runner, use normal floating levels so the desktop cannot intercept
        // the lookup. No mouse events are generated in either case.
        let isolated = ProcessInfo.processInfo.environment["ATTENTION_TEST_DISPLAY"] == "isolated"
        if isolated { sticky.center() }
        let frame = sticky.frame
        let base = isolated ? NSWindow.Level.floating.rawValue - 1 : Int(CGWindowLevelForKey(.desktopWindow)) - 3
        func window(_ offset: Int) -> NSPanel {
            let window = NSPanel(
                contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            window.hidesOnDeactivate = false
            window.backgroundColor = .white
            window.level = .init(rawValue: base + offset)
            window.orderFrontRegardless()
            return window
        }
        let underlying = window(0)
        let anchor = window(2)
        defer { [sticky, underlying, anchor].forEach { $0.orderOut(nil) } }
        let title = CGPoint(x: frame.minX + 40, y: frame.maxY - 17)
        let body = CGPoint(x: frame.midX, y: frame.midY)
        for passive in [false, true, false] {
            sticky.orderOut(nil)
            if model.clickThrough != passive { model.toggleClickThrough() }
            controller.sync(note)
            sticky.level = .init(rawValue: base + 1)
            sticky.orderFrontRegardless()
            sticky.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            let expected = passive ? underlying.windowNumber : sticky.windowNumber
            for point in [title, body] {
                let hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: anchor.windowNumber)
                #expect(hit == expected, "Point \(point), click-through \(passive), sticky \(sticky.windowNumber)")
            }
        }
    }

    @Test func returningNotesStayPassiveUntilTheUserOpensOrCreatesANote() throws {
        _ = NSApplication.shared
        let model = Notebook(url: nil, sample: Samples.book())
        let waiting = try #require(model.book.notes.first { $0.phase == .waiting })
        model.toggleClickThrough()
        model.tick(.now.addingTimeInterval(7200), allowSound: false)
        let returned = try #require(model.openNotes.first { $0.id == waiting.id })
        let controller = PanelController(returned, model: model, occupied: [])
        #expect(controller.panel.ignoresMouseEvents && !controller.panel.canBecomeKey)
        #expect(!Notebook(url: nil, sample: model.book).clickThrough)
        model.present(returned.id)
        #expect(!model.clickThrough)
        model.toggleClickThrough()
        model.newNote()
        #expect(!model.clickThrough && model.requestedEditor != nil)
        model.toggleHidden()
        model.toggleClickThrough()
        #expect(model.hidden && !model.clickThrough)
    }

    @Test func previewCanNeverReceiveTyping() throws {
        _ = NSApplication.shared
        let book = Samples.book()
        let note = try #require(book.notes.first)
        let model = Notebook(url: nil, sample: book)
        let controller = PanelController(note, model: model, occupied: [], preview: true)
        let panel = controller.panel
        model.toggleClickThrough()
        controller.sync(note)
        model.toggleClickThrough()
        controller.sync(note)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.canBecomeKey && !panel.canBecomeMain && !panel.isVisible)
        for mark in [Brand.standardMark, Brand.passiveMark] {
            #expect(mark.isTemplate && mark.size == CGSize(width: 19, height: 19))
            #expect(mark.tiffRepresentation != nil)
        }
        #expect(Brand.standardMark.tiffRepresentation != Brand.passiveMark.tiffRepresentation)
    }
}
