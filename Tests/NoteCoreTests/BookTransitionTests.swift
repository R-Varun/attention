import Foundation
import NoteCore
import Testing

struct BookTransitionTests {
    let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private func sampleBook() -> Book {
        var note = Note(now: start)
        note.title = "Choose a sample"
        note.steps = [Step("Measure", checked: true)]
        note.folded = true
        var book = Book()
        book.notes = [note]
        book.session = Session(noteID: note.id, isBreak: false, duration: 1500, now: start)
        return book
    }

    @Test func invalidRequestsLeaveTheWholeBookAlone() {
        let original = sampleBook()
        var book = original
        let missing = UUID()
        let due = start.addingTimeInterval(60)
        let id = book.notes[0].id
        book.wait(missing, reason: "Compare", until: due, now: start)
        book.resume(missing, now: due)
        book.archive(missing, now: due)
        book.resolve(missing, outcome: "Blue", now: due)
        book.resume(id, now: due)
        book.wait(id, reason: " \n", until: due, now: start)
        book.wait(id, reason: "Compare", until: start, now: start)
        book.wait(id, reason: "Compare", until: start, now: due)
        #expect(book == original)
    }

    @Test func waitingStopsTimerAndSupportsEarlyReturnOrOneWakeAfterSleep() {
        var book = sampleBook()
        let id = book.notes[0].id
        let tomorrow = start.addingTimeInterval(86_400)
        book.wait(id, reason: "  New sample ", until: tomorrow, now: start)
        #expect(book.notes[0].phase == .waiting)
        #expect(book.notes[0].returnAt == tomorrow)
        #expect(book.notes[0].blocker == "New sample")
        #expect(book.session == nil)
        let waiting = book
        book.wait(id, reason: "Other", until: tomorrow, now: start)
        #expect(book == waiting)
        #expect(book.wakeDue(at: tomorrow.addingTimeInterval(-0.01)).isEmpty)

        let early = start.addingTimeInterval(60)
        book.resume(id, now: early)
        #expect(book.notes[0].phase == .open)
        #expect(!book.notes[0].folded)
        #expect(book.notes[0].returnAt == nil)
        #expect(book.notes[0].blocker == "New sample")
        #expect(book.notes[0].touched == early)
        #expect(book.wakeDue(at: tomorrow).isEmpty)

        book = waiting
        var later = Note(now: start)
        later.title = "Another sample"
        book.notes.append(later)
        book.wait(later.id, reason: "Shipping", until: tomorrow.addingTimeInterval(10), now: start)
        #expect(book.wakeDue(at: tomorrow) == [id])
        #expect(!book.notes[0].folded)
        #expect(book.notes[0].touched == tomorrow)
        #expect(book.notes[0].returnAt == nil)
        #expect(book.notes[0].blocker == "New sample")
        #expect(book.wakeDue(at: tomorrow.addingTimeInterval(100)) == [later.id])
        #expect(book.wakeDue(at: tomorrow.addingTimeInterval(200)).isEmpty)
    }

    @Test func completionsAreIndependentNewestFirstSnapshots() {
        var book = sampleBook()
        let id = book.notes[0].id
        let first = start.addingTimeInterval(400)
        book.resolve(id, outcome: " Use blue ", now: first)
        #expect(book.session == nil)
        #expect(book.history.count == 1)
        let snapshot = book.history[0]
        #expect(snapshot.date == first)
        #expect(snapshot.note == book.notes[0])
        #expect(snapshot.note.outcome == "Use blue")
        #expect(snapshot.note.steps[0].checked)
        let done = book
        book.resolve(id, outcome: "Duplicate", now: first)
        book.archive(id, now: first)
        #expect(book == done)

        book.resume(id, now: first)
        #expect(book.notes[0].id == id)
        #expect(book.notes[0].phase == .open)
        #expect(book.notes[0].outcome.isEmpty)
        #expect(!book.notes[0].folded)
        book.notes[0].title = "Reconsider"
        book.notes[0].steps[0].checked = false
        book.resolve(id, outcome: "", now: start)  // Simulate a wall clock correction.
        #expect(book.history.map(\.date) == [first, start])
        #expect(book.history[0] == snapshot)
        #expect(book.history[1].note.title == "Reconsider")
        #expect(!book.history[1].note.steps[0].checked)
        #expect(book.history[1].id != snapshot.id)
    }

    @Test func archiveAndResolutionCancelReturnsAndRespectOtherTimers() {
        for destination in [Phase.archived, .done] {
            var book = sampleBook()
            let id = book.notes[0].id
            let due = start.addingTimeInterval(900)
            book.wait(id, reason: "Needs a swatch", until: due, now: start)
            var other = Note(now: start)
            other.title = "Other task"
            book.notes.append(other)
            let timer = Session(noteID: other.id, isBreak: true, duration: 300, now: start)
            book.session = timer
            if destination == .archived {
                book.archive(id, now: due)
                book.resolve(id, outcome: "Already archived", now: due)
                #expect(book.history.isEmpty)
            } else {
                book.resolve(id, outcome: "", now: due)
                #expect(book.history.count == 1)
            }
            #expect(book.notes[0].phase == destination)
            #expect(book.notes[0].returnAt == nil)
            #expect(book.wakeDue(at: due).isEmpty)
            book.resume(id, now: due)
            #expect(book.notes[0].phase == .open)
            #expect(!book.notes[0].folded)
            #expect(book.notes[0].blocker == "Needs a swatch")
            #expect(book.session == timer)
            book.archive(other.id, now: due)
            #expect(book.session == nil)
        }
    }

    @Test func aBlankDraftRequiresContentToArchiveOrResolve() {
        let draft = Note(now: start)
        var book = Book()
        book.notes = [draft]
        book.archive(draft.id, now: start)
        book.resolve(draft.id, outcome: " \n", now: start)
        #expect(book.notes == [draft])
        #expect(book.history.isEmpty)
        book.resolve(draft.id, outcome: "Keep it", now: start)
        #expect(book.history.first?.note.outcome == "Keep it")
    }
}
