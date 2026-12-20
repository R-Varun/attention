import AppKit
import NoteCore
import Testing

@testable import Attention

@MainActor
struct DesktopTests {
    private let frame = CGRect(x: 0, y: 50, width: 1440, height: 830)

    private func fixture() -> Notebook {
        var book = Samples.book()
        var extra = Note()
        extra.title = "Gather feedback"
        extra.folded = true
        extra.placement = Placement(x: 30, top: 625, width: 401, height: 282)
        book.notes.append(extra)
        book.currentEffortID = book.notes[0].effortKey
        book.session = Session(noteID: extra.id, isBreak: false, duration: 900, now: .now)
        return Notebook(url: nil, sample: book)
    }

    @Test func groupCommandsLeaveContentHistoryAndTimerAlone() throws {
        let model = fixture()
        let before = model.book
        let desktop = model.desktop
        let chosen = try #require(model.openNotes.last)
        desktop.apply(.tile(.left), model: model, display: 8, source: nil)
        desktop.apply(.focus, model: model, display: 9, source: chosen.id)
        #expect(desktop.settings.display == 8)
        #expect(desktop.settings.orderedIDs.first == chosen.id)
        #expect(model.openNotes.filter { !$0.folded }.map(\.id) == [chosen.id])
        desktop.apply(.fold, model: model, display: nil, source: nil)
        #expect(model.openNotes.allSatisfy { $0.folded })
        desktop.apply(.expand, model: model, display: nil, source: nil)
        #expect(model.openNotes.allSatisfy { !$0.folded })
        #expect(model.book.notes.map(\.revision) == before.notes.map(\.revision))
        #expect(model.book.history == before.history)
        #expect(model.book.session == before.session)
        desktop.apply(.restore, model: model, display: nil, source: nil)
        #expect(model.book == before)
        #expect(!desktop.tiled)
    }

    @Test func editedNoteKeepsPlaceAndReturnedNotesFillTheGap() throws {
        let model = fixture()
        let desktop = model.desktop
        let chosen = try #require(model.openNotes.last)
        let first = try #require(model.openNotes.first)
        model.toggleCurrent(first.id)
        desktop.apply(.sort(.title), model: model, display: 4, source: nil)
        func layout() -> NoteGrid.Plan {
            desktop.plan(notes: model.openNotes, current: model.book.currentEffortID, in: frame) { _ in 252 }
        }
        let start = layout()
        model.edit(chosen.id) { $0.title = "Zebra" }
        #expect(layout().frames == start.frames)
        desktop.apply(.sort(.title), model: model, display: 4, source: nil)
        let reordered = layout()
        #expect(reordered.frames[chosen.id] != start.frames[chosen.id])
        model.wait(first.id, for: "A reply", until: Date().addingTimeInterval(600))
        let during = layout()
        #expect(during.frames.count == 1)
        #expect(during.frames[chosen.id]?.maxY == frame.maxY - NoteGrid.inset)
        model.resume(first.id)
        #expect(layout().frames.count == 2)
        model.resolve(chosen.id, outcome: "Done")
        _ = layout()
        desktop.apply(.restore, model: model, display: nil, source: nil)
        #expect(model.note(chosen.id)?.phase == .done)
        #expect(model.note(chosen.id)?.outcome == "Done")
    }

    @Test func restoreAfterRestartRestoresFoldsButPreservesLaterEdits() throws {
        let name = "grid.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = fixture()
        let first = try #require(model.openNotes.first)
        let second = try #require(model.openNotes.last)
        model.desktop.load(defaults)
        model.desktop.apply(.fold, model: model, display: 72, source: nil)
        model.edit(first.id) { $0.detail = "New words" }
        let reopened = Notebook(url: nil, sample: model.book)
        reopened.desktop.load(defaults)
        #expect(reopened.desktop.settings == model.desktop.settings)
        reopened.desktop.apply(.restore, model: reopened, display: nil, source: nil)
        #expect(reopened.note(first.id)?.folded == false)
        #expect(reopened.note(second.id)?.folded == true)
        #expect(reopened.note(second.id)?.placement == second.placement)
        #expect(reopened.note(first.id)?.detail == "New words")
    }

    @Test func keepTopClearReservesSpaceWithoutChangingLayoutPreferencesOrTheBook() throws {
        let name = "clearTop.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = fixture()
        // With no current effort, a manually promoted note stays first on relaunch.
        let first = try #require(model.openNotes.first)
        model.toggleCurrent(first.id)
        let before = model.book
        let desktop = model.desktop
        desktop.load(defaults)
        desktop.apply(.tile(.left), model: model, display: 4, source: nil)
        let chosen = try #require(model.openNotes.last?.id)
        desktop.prioritize(chosen)
        let old = desktop.settings
        // A saved arrangement from before the margin preference still decodes.
        let reopened = NoteDesktop()
        reopened.load(defaults)
        #expect(reopened.settings == old)
        #expect(reopened.settings.keepTopClear == nil)

        func layout(_ desktop: NoteDesktop, _ screen: CGRect) -> NoteGrid.Plan {
            desktop.plan(notes: model.openNotes, current: model.book.currentEffortID, in: screen) { _ in 240 }
        }
        let original = layout(desktop, frame)
        desktop.apply(.keepTopClear, model: model, display: 9, source: nil)
        #expect(desktop.settings.display == 4 && desktop.settings.corner == .left)
        #expect(desktop.settings.orderedIDs == old.orderedIDs)
        #expect(ArrangeOptions(model: model).checked(.keepTopClear))
        let shifted = layout(desktop, frame)
        #expect(shifted.frames == original.frames.mapValues { $0.offsetBy(dx: 0, dy: -160) })
        let saved = NoteDesktop()
        saved.load(defaults)
        #expect(layout(saved, frame).frames == shifted.frames)
        desktop.apply(.keepTopClear, model: model, display: 9, source: nil)
        #expect(layout(desktop, frame).frames == original.frames)
        desktop.apply(.restore, model: model, display: nil, source: nil)
        #expect(model.book == before)
    }

    @Test func clearTopCanStartAGridAndLeavesRoomForTheEditorOnSmallDisplays() throws {
        let model = fixture()
        let desktop = model.desktop
        desktop.apply(.keepTopClear, model: model, display: 7, source: nil)
        #expect(desktop.settings.corner == .right && desktop.settings.display == 7)
        let small = CGRect(x: -900, y: -100, width: 760, height: 265)
        let layout = desktop.plan(notes: model.openNotes, current: model.book.currentEffortID, in: small) { _ in 430 }
        let first = try #require(model.openNotes.first)
        let editor = try #require(layout.frames[first.id])
        #expect(editor.height >= NoteGrid.minHeight && editor.maxX == small.maxX - NoteGrid.inset)
        #expect(layout.frames.count == model.openNotes.count)
        #expect(layout.frames.values.allSatisfy { small.contains($0) && $0.maxY <= editor.maxY })
        desktop.apply(.restore, model: model, display: nil, source: nil)
        #expect(!desktop.tiled && !ArrangeOptions(model: model).checked(.keepTopClear))
    }

    @Test func panelRestoresItsOriginalManualFrameAfterTiling() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let model = fixture()
        model.hidden = true
        let note = try #require(model.openNotes.last)
        let controller = PanelController(note, model: model, occupied: [])
        let original = controller.panel.frame
        let placement = model.note(note.id)?.placement
        model.desktop.apply(.expand, model: model, display: screen.attentionID, source: nil)
        let tiles = model.desktop.plan(
            notes: model.openNotes, current: model.book.currentEffortID,
            in: screen.visibleFrame
        ) { _ in 213 }
        let tile = try #require(tiles.frames[note.id])
        controller.sync(try #require(model.note(note.id)), tile: tile)
        controller.fit(357)
        #expect(controller.panel.frame == tile)
        #expect(model.note(note.id)?.placement == placement)
        #expect(controller.panel.styleMask.contains(.miniaturizable))
        model.desktop.apply(.restore, model: model, display: nil, source: nil)
        controller.sync(try #require(model.note(note.id)))
        #expect(controller.panel.frame == original)
        #expect(!controller.panel.isVisible && model.hidden)
    }
}
