import Foundation
import NoteCore
import Testing

@testable import Attention

@MainActor struct EffortTests {
    private func draft(_ id: String = "personal/example") -> CardRequest {
        var request = CardRequest(.update, owner: "personal")
        request.id = id
        request.revision = "new"
        request.title = "Should we ship?"
        return request
    }

    @Test func existingAndFutureNotesAreEffortsWithoutConversion() throws {
        let model = Notebook(url: nil, sample: Samples.book())
        var list = CardRequest(.list, owner: "personal")
        list.includeDone = true
        let original = model.book
        #expect(try model.receive(list).cards.isEmpty)
        model.access.allPersonal = true
        let existing = try model.receive(list)
        #expect(existing.cards.count == 4)
        #expect(model.book == original)
        #expect(try model.receive(CardRequest(.list, owner: "other")).cards.isEmpty)
        model.newNote()
        let id = try #require(model.requestedEditor)
        #expect(try model.receive(list).cards.count == 4)
        model.edit(id) { $0.title = "Send a reminder" }
        let key = "personal/\(id.uuidString.lowercased())"
        list.query = "reminder"
        let plain = try #require(model.receive(list).cards.first)
        #expect(plain.id == key)
        model.toggleCurrent(id)
        #expect(try model.receive(list).current == key)
        var update = CardRequest(.update, owner: "personal")
        update.id = key
        update.revision = plain.revision
        update.steps = ["Check the reply"]
        let updated = try #require(model.receive(update).cards.first)
        #expect(updated.id == key)
        #expect(model.note(id)?.effortID == nil)
        model.access.allPersonal = false
        #expect(try model.receive(list).cards.isEmpty)
        #expect(try model.receive(list).current.isEmpty)
        model.access.allPersonal = true
        var close = CardRequest(.resolve, owner: "personal")
        close.id = key
        close.revision = updated.revision
        let response = try model.receive(close)
        #expect(response.current.isEmpty && response.cards.first?.state == .done)
        #expect(model.book.history.first?.note.id == id)
        #expect(model.book.notes.count == 5)
    }

    @Test func privateNotesResistExactIDsAndStaleClientsAfterRestart() throws {
        let name = "AttentionTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = Notebook(url: nil, sample: Samples.book())
        model.restoreAccess(using: defaults)
        model.access.allPersonal = true
        let note = try #require(model.openNotes.first)
        model.toggleCurrent(note.id)
        try model.share(note.id, key: nil)
        let restored = Notebook(url: nil, sample: model.book)
        restored.restoreAccess(using: defaults)
        #expect(restored.access.allPersonal)
        var list = CardRequest(.list, owner: "personal")
        list.id = note.effortKey
        let result = try restored.receive(list)
        #expect(result.cards.isEmpty && result.current.isEmpty)
        var stale = draft(note.effortKey)
        stale.revision = note.revision
        #expect(throws: EffortError.missing) { try restored.receive(stale) }
        #expect(throws: EffortError.missing) { try restored.receive(draft(note.effortKey)) }
        #expect(restored.book == model.book)
        try restored.share(note.id, key: note.effortKey)
        #expect(try restored.receive(list).cards.count == 1)
    }

    @Test func currentIsLocalAndWorkspaceKeysDoNotCrossOwners() throws {
        let model = Notebook(url: nil, sample: Samples.book())
        let first = try #require(model.openNotes.first)
        model.toggleCurrent(first.id)
        #expect(model.book.currentEffortID == first.effortKey)
        #expect(try model.receive(CardRequest(.list, owner: "personal")).current.isEmpty)
        model.access.allPersonal = true
        model.newNote()
        let id = try #require(model.requestedEditor)
        model.edit(id) { $0.title = "Another note" }
        #expect(model.entries.first?.note.id == first.id)
        #expect(throws: EffortError.invalid) { try model.share(id, key: first.effortKey) }
        try model.share(first.id, key: "other/launch")
        #expect(model.book.currentEffortID == "other/launch")
        #expect(try model.receive(CardRequest(.list, owner: "other")).current == "other/launch")
        let personal = try model.receive(CardRequest(.list, owner: "personal"))
        #expect(personal.current.isEmpty)
        #expect(!personal.cards.contains { $0.id == "other/launch" })
        model.archive(first.id)
        #expect(model.book.currentEffortID == nil)
    }

    @Test func roughThoughtCanGrowWithoutAnotherRecord() throws {
        let model = Notebook(url: nil)
        model.hidden = true
        let first = try #require(model.receive(draft()).cards.first)
        #expect(first.steps.isEmpty)
        #expect(model.hidden && model.requestedEditor == nil)
        var change = CardRequest(.update, owner: "personal")
        change.id = first.id
        change.revision = first.revision
        change.steps = ["Ask for feedback", "Check the build"]
        let next = try #require(model.receive(change).cards.first)
        change.revision = next.revision
        change.steps = nil
        change.check = next.steps.map(\.id)
        let checked = try #require(model.receive(change).cards.first)
        #expect(checked.steps.allSatisfy { $0.checked })
        #expect(checked.state == .open && checked.title == first.title)
        #expect(model.book.history.isEmpty && model.openNotes.count == 1)
        #expect(throws: EffortError.conflict) { try model.receive(change) }
        #expect(throws: EffortError.conflict) { try model.receive(draft()) }
    }

    @Test func localKeystrokeWinsAndCurrentSurvivesRelaunch() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "book.json")
        let model = Notebook(url: url)
        model.newNote()
        let id = try #require(model.openNotes.first?.id)
        model.edit(id) { $0.detail = "Rough idea" }
        try model.share(id, key: "personal/idea", current: true)
        let list = CardRequest(.list, owner: "personal")
        var old = draft("personal/idea")
        old.revision = try model.receive(list).cards.first?.revision
        model.edit(id) { $0.detail = "My edit" }
        #expect(throws: EffortError.conflict) { try model.receive(old) }
        #expect(model.flush())
        let restored = Notebook(url: url)
        let response = try restored.receive(list)
        #expect(response.current == "personal/idea")
        #expect(response.cards.first?.detail == "My edit")
        #expect(response.cards.first?.revision == model.note(id)?.revision)
        restored.toggleCurrent(id)
        #expect(restored.book.currentEffortID == nil)
    }

    @Test func privateOtherOwnerAndOldSnapshotsStayOut() throws {
        let model = Notebook(url: nil)
        model.newNote()
        let id = try #require(model.openNotes.first?.id)
        model.edit(id) { $0.title = "Private" }
        let list = CardRequest(.list, owner: "personal")
        let another = try #require(model.receive(draft("personal/second")).cards.first)
        #expect(throws: EffortError.invalid) { try model.share(id, key: another.id) }
        try model.share(id, key: "other/idea", current: true)
        #expect(try model.receive(list).cards.count == 1)
        var focus = CardRequest(.focus, owner: "personal")
        focus.id = another.id
        focus.revision = another.revision
        focus.previous = ""
        #expect(throws: EffortError.owner) { try model.receive(focus) }
        #expect(throws: EffortError.owner) { try model.receive(draft("other/idea")) }
        #expect(throws: EffortError.invalid) { try model.share(id, key: "personal/../other") }
        try model.share(id, key: nil)
        try model.share(id, key: "personal/idea", current: true)
        model.resolve(id, outcome: "Accepted")
        #expect(model.book.currentEffortID == nil)
        model.find(.shared)
        #expect(model.entries.count == 2)
        try model.share(id, key: nil)
        model.resume(id)
        model.edit(id) { $0.title = "" }
        model.discardBlank(id)
        #expect(model.note(id)?.effortID == nil)
        #expect(model.book.history.count == 1)
        var all = list
        all.includeDone = true
        #expect(try model.receive(all).cards.map(\.id) == [another.id])
        #expect(model.entries.count == 1)
    }

    @Test func freshCaptureNeverReusesAClearedSharedCard() throws {
        let model = Notebook(url: nil)
        _ = try model.receive(draft())
        let id = try #require(model.openNotes.first?.id)
        model.toggleCurrent(id)
        model.edit(id) { $0.title = "" }
        model.newNote()
        let fresh = try #require(model.requestedEditor)
        #expect(fresh != id)
        model.edit(fresh) { $0.title = "Private reminder" }
        model.discardBlank(id)
        #expect(model.book.currentEffortID == nil)
        #expect(try model.receive(CardRequest(.list, owner: "personal")).cards.isEmpty)
    }

    @Test func failedWriteLeavesLastGoodBookInMemory() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "book.json")
        let model = Notebook(url: url)
        let first = try #require(model.receive(draft()).cards.first)
        try Data("unreadable".utf8).write(to: url)
        var change = draft()
        change.revision = first.revision
        change.title = "New content"
        #expect(throws: (any Error).self) { try model.receive(change) }
        #expect(model.openNotes.first?.title == first.title)
        #expect(try Data(contentsOf: url) == Data("unreadable".utf8))
    }

    @Test func timerAndWaitUseExistingLifecycle() throws {
        let model = Notebook(url: nil)
        let first = try #require(model.receive(draft()).cards.first)
        let id = try #require(model.openNotes.first?.id)
        model.toggleCurrent(id)
        model.start(id)
        var wait = CardRequest(.wait, owner: "personal")
        wait.id = first.id
        wait.revision = first.revision
        wait.reason = "Need signoff"
        wait.minutes = 10
        let result = try model.receive(wait)
        #expect(result.current.isEmpty && model.book.session == nil)
        #expect(result.cards.first?.state == .waiting)
        model.tick(.now.addingTimeInterval(605))
        #expect(model.openNotes.first?.id == id)
        #expect(model.book.currentEffortID == nil)
    }
}
