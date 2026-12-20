import Foundation
import NoteCore

/// The app can sleep indefinitely until a note actually needs attention.
enum WakeSchedule {
    static func next(in book: Book, after now: Date, displayingNotes: Bool) -> Date? {
        var next: Date?
        func include(_ date: Date) { next = min(next ?? date, date) }
        for note in book.notes {
            if note.phase == .waiting, let date = note.returnAt {
                include(max(now, date))
            } else if note.phase == .open && !note.isEmpty {
                let review = note.touched.addingTimeInterval(Note.reviewInterval)
                if review > now { include(review) }
            }
        }
        if let timer = book.session, let end = timer.deadline, end > now {
            // Align to the deadline to avoid gaining a second after every wake.
            if displayingNotes {
                let remaining = timer.remaining(at: now)
                include(end.addingTimeInterval(-Double(max(0, remaining - 1))))
            } else {
                include(end)
            }
        }
        return next
    }
}
