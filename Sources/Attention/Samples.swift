import Foundation
import NoteCore

enum Samples {
    static func book() -> Book {
        var book = Book()
        var focus = Note()
        focus.title = "Ship the new checkout?"
        focus.detail = "Keep the old flow if errors rise on mobile."
        focus.steps = [Step("Check the payment logs", checked: true), Step("Compare both flows on a phone")]
        var handoff = Note()
        handoff.title = "Review the draft"
        handoff.detail = "Look for claims without sources."
        handoff.tint = .mist
        var complete = Note()
        complete.title = "Pick a release window"
        complete.detail = "Leave time to undo the change."
        complete.steps = [Step("Check support coverage", checked: true)]
        var past = Note()
        past.title = "Revisit the pricing page"
        past.tint = .iris
        book.notes = [focus, handoff, complete, past]
        book.wait(handoff.id, reason: "Waiting for the comparison", until: .now.addingTimeInterval(3600), now: .now)
        book.resolve(
            complete.id, outcome: "Tuesday at 10. Support is online then.", now: .now.addingTimeInterval(-3600))
        book.archive(past.id, now: .now.addingTimeInterval(-7200))
        return book
    }
}
