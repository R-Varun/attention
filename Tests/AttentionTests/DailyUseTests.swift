import AppKit
import Foundation
import NoteCore
import Testing

@testable import Attention

@MainActor
struct DailyUseTests {
    private func withStore(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory.appending(path: "book.json"))
    }

    @Test func notesSurviveSwitchingAwayAndRelaunch() throws {
        try withStore { url in
            let model = Notebook(url: url)
            model.newNote()
            model.newNote()
            #expect(model.openNotes.count == 1)
            let id = try #require(model.requestedEditor)
            model.edit(id) {
                $0.title = "Check failures"
                $0.steps = [Step("In progress")]
            }
            model.edit(id, content: false) {
                $0.fitHeight = false
                $0.folded = true
                $0.placement = Placement(x: 123, top: 770, width: 360, height: 312)
            }
            #expect(model.flush())
            let restored = Notebook(url: url)
            #expect(restored.note(id) == model.note(id))
            #expect(restored.requestedEditor == nil)
            restored.newNote()
            #expect(restored.openNotes.count == 2)
        }
    }

    @Test func returningWorkRespectsHiddenModeAndNeverRequestsTyping() throws {
        try withStore { url in
            let model = Notebook(url: url)
            model.newNote(typing: false)
            let id = try #require(model.openNotes.first?.id)
            model.edit(id) { $0.title = "Read the review" }
            model.start(id)
            model.wait(id, for: "Waiting for tests", until: .now.addingTimeInterval(300))
            let restored = Notebook(url: url)
            restored.toggleHidden()
            #expect(restored.openNotes.isEmpty)
            #expect(restored.book.session == nil)
            restored.find(.waiting)
            #expect(restored.entries.first?.note.id == id)
            restored.tick(.now.addingTimeInterval(360))
            #expect(restored.hidden && restored.requestedEditor == nil)
            #expect(restored.openNotes.first?.blocker == "Waiting for tests")
            #expect(restored.entries.isEmpty)
            var callbacks = 0
            restored.changed = { callbacks += 1 }
            restored.tick(.now.addingTimeInterval(370))
            #expect(callbacks == 0)
            #expect(Notebook(url: url).openNotes.count == 1)
        }
    }

    @Test func clearingAReopenedNotePreservesPastDecisions() throws {
        try withStore { url in
            let model = Notebook(url: url)
            model.newNote()
            let id = try #require(model.openNotes.first?.id)
            model.edit(id) { $0.title = "Choose a date" }
            model.resolve(id, outcome: "December")
            model.resume(id)
            model.edit(id) { $0.title = "Choose a new date" }
            model.resolve(id, outcome: "January")
            model.resume(id)
            model.edit(id) { $0.title = "" }
            model.discardBlank(id)
            #expect(model.issue == nil)
            let restored = Notebook(url: url)
            restored.find(.done)
            #expect(restored.entries.count == 2)
            restored.library.query = "december"
            #expect(restored.entries.map(\.note.title) == ["Choose a date"])
            #expect(restored.openNotes.isEmpty)
        }
    }

    @Test func movingDoesNotClearReview() throws {
        var book = Book()
        var note = Note(now: .now.addingTimeInterval(-180000))
        note.title = "Review the latest draft"
        book.notes = [note]
        let model = Notebook(url: nil, sample: book)
        model.edit(note.id, content: false) {
            $0.tint = .iris
            $0.pinned = false
        }
        model.find(.review)
        #expect(model.reviewCount == 1 && model.entries.count == 1)
        model.keep(note.id)
        #expect(model.reviewCount == 0 && model.entries.isEmpty)
        model.archive(note.id)
        model.find(.archived)
        #expect(model.entries.count == 1 && model.book.history.isEmpty)
    }

    @Test func failedReadAndFailedSaveAreRecoverable() throws {
        try withStore { url in
            let broken = Data("broken".utf8)
            try broken.write(to: url)
            let model = Notebook(url: url)
            model.newNote()
            #expect(model.locked && model.openNotes.isEmpty)
            #expect(try Data(contentsOf: url) == broken)
            try JSONEncoder().encode(Book()).write(to: url)
            model.retry()
            #expect(!model.locked)
            model.newNote()
            let id = try #require(model.openNotes.first?.id)
            model.edit(id) { $0.title = "Unsaved change" }
            try broken.write(to: url)
            #expect(!model.flush() && model.issue != nil)
            #expect(try Data(contentsOf: url) == broken)
            try JSONEncoder().encode(Book()).write(to: url)
            model.retry()
            #expect(model.issue == nil)
            #expect(Notebook(url: url).openNotes.first?.title == "Unsaved change")
        }
    }
}

@MainActor
struct PanelTests {
    @Test func panelsPreserveTopEdgeAndRecoverOffScreen() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        var sample = Book()
        var note = Note()
        note.title = "Finish the comparison"
        note.placement = Placement(x: -99999, top: -99999, width: 350, height: 262)
        sample.notes = [note]
        let model = Notebook(url: nil, sample: sample)
        let controller = PanelController(note, model: model, occupied: [])
        let panel = controller.panel
        #expect(screen.visibleFrame.contains(panel.frame))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(!panel.isVisible && !panel.isKeyWindow)
        #expect(!panel.isOpaque && panel.level == .floating)
        let top = panel.frame.maxY
        model.edit(note.id, content: false) { $0.folded = true }
        controller.sync(try #require(model.note(note.id)))
        #expect(panel.frame.height == PanelController.foldHeight)
        #expect(panel.frame.maxY == top)
        #expect(model.note(note.id)?.placement?.height == 262)
        model.edit(note.id, content: false) {
            $0.folded = false
            $0.pinned = false
        }
        controller.sync(try #require(model.note(note.id)))
        #expect(panel.frame.height == 262 && panel.frame.maxY == top)
        #expect(panel.level == .normal)
        controller.fit(365)
        #expect(panel.frame.height == 365)
        model.edit(note.id, content: false) { $0.fitHeight = false }
        controller.fit(210)
        #expect(panel.frame.height == 365)
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }
}
