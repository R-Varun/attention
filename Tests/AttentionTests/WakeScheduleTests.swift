import Foundation
import NoteCore
import Testing

@testable import Attention

struct WakeScheduleTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    @Test func idleHasNoHeartbeat() {
        var book = Book()
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: true) == nil)
        book.notes = [Note(now: now)]
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: true) == nil)
        book.notes[0].title = "Active"
        let review = now.addingTimeInterval(172800)
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: true) == review)
        #expect(WakeSchedule.next(in: book, after: review, displayingNotes: true) == nil)
        book.archive(book.notes[0].id, now: now)
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: false) == nil)
    }

    @Test func hiddenTimerOnlyNeedsItsDeadline() {
        var book = Book()
        book.session = Session(noteID: UUID(), isBreak: false, duration: 1500, now: now)
        let end = now.addingTimeInterval(1500)
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: false) == end)
        #expect(
            WakeSchedule.next(in: book, after: now.addingTimeInterval(2.3), displayingNotes: true)
                == now.addingTimeInterval(3))
        #expect(WakeSchedule.next(in: book, after: end, displayingNotes: true) == nil)
        book.session?.pause(at: now)
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: true) == nil)
    }

    @Test func earlierReturnWinsAndOverdueWorkRunsOnce() {
        var book = Book()
        let soon = now.addingTimeInterval(120)
        book.notes = [Note(now: now), Note(now: now)]
        for i in book.notes.indices {
            book.notes[i].title = "Approval"
            book.wait(book.notes[i].id, reason: "Reply", until: i == 0 ? now.addingTimeInterval(600) : soon, now: now)
        }
        #expect(WakeSchedule.next(in: book, after: now, displayingNotes: false) == soon)
        let wake = now.addingTimeInterval(900)
        #expect(WakeSchedule.next(in: book, after: wake, displayingNotes: true) == wake)
        #expect(book.wakeDue(at: wake).count == 2)
        #expect(book.wakeDue(at: wake).isEmpty)
        #expect(WakeSchedule.next(in: book, after: wake, displayingNotes: true) == wake.addingTimeInterval(172800))
    }
}
