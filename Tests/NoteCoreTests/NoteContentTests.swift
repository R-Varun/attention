import Foundation
import NoteCore
import Testing

struct NoteContentTests {
    let now = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func whitespaceAndMetadataDoNotGiveDraftsContent() {
        var note = Note(now: now)
        note.title = "  "
        note.detail = "\t\n"
        note.steps = [Step(" \n ", checked: true)]
        note.blocker = " "
        note.outcome = "\r"
        note.folded = true
        #expect(note.isEmpty)
        #expect(note.displayTitle == "Untitled")
        #expect(note.plainText.isEmpty)

        note.blocker = "Pending"
        #expect(!note.isEmpty)
        note.blocker = ""
        note.outcome = "Decided"
        #expect(!note.isEmpty)
    }

    @Test func titleFallsBackToTheFirstMeaningfulLineThenStep() {
        var note = Note(now: now)
        note.steps = [Step(" "), Step(" First check "), Step("Second check")]
        #expect(note.displayTitle == "First check")
        #expect(!note.isEmpty)
        note.detail = "\n  \n  First criterion  \nSecond criterion"
        #expect(note.displayTitle == "First criterion")
        note.title = "  Question?\n"
        #expect(note.displayTitle == "Question?")
    }

    @Test func pastePreservesOrderCheckedStateAndLiteralPunctuation() {
        let pasted =
            "  - [ ] First\r\n* [X] Second\n\t+ [x] Third\n• Fourth\n"
            + "1. Fifth\n2) Sixth\n☑ Seventh\n[ ] Eighth\n\n- [x]\n-\n"
            + "-3 degrees\n[link](url)\n Final  line "
        let steps = Step.parse(pasted)
        #expect(
            steps.map(\.text) == [
                "First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth",
                "-3 degrees", "[link](url)", "Final  line",
            ])
        #expect(steps.filter(\.checked).map(\.text) == ["Second", "Third", "Seventh"])
        #expect(Set(steps.map(\.id)).count == steps.count)
    }

    @Test func copyIncludesWrittenContextAndCheckStates() {
        var note = Note(now: now)
        note.title = " Choose a tile "
        note.detail = "Compare samples.\nCheck the edges."
        note.steps = [Step("Inspect"), Step(" "), Step("Measure", checked: true)]
        note.blocker = "Sample due"
        note.outcome = "Use blue"
        #expect(
            note.plainText == """
                # Choose a tile

                Compare samples.
                Check the edges.

                - [ ] Inspect
                - [x] Measure

                Blocker: Sample due

                Outcome: Use blue
                """)
        let copiedTasks = note.plainText.components(separatedBy: "\n\n")[2]
        #expect(Step.parse(copiedTasks).map(\.checked) == [false, true])
    }

    @Test func fragmentsMatchAllContentInEveryPhase() {
        var note = Note(now: now)
        note.title = "Résumé"
        note.detail = "Choose a hue"
        note.steps = [Step("Collect swatches")]
        note.blocker = "Delivery due"
        note.outcome = "Ultramarine"
        for phase in [Phase.open, .waiting, .archived, .done] {
            note.phase = phase
            for query in ["  RESU ", "SE A H", "WATCH", "liver", "mari", " "] {
                #expect(note.matches(query))
            }
            #expect(!note.matches("absent"))
        }
    }

    @Test func reviewUsesLastTouchAndIncludesThe48HourBoundary() {
        var note = Note(now: now)
        let due = now.addingTimeInterval(48 * 3600)
        #expect(!note.needsReview(at: due))
        note.detail = "Consider the sample"
        note.steps = [Step("Read", checked: true)]
        note.placement = Placement(x: 12, top: 22, width: 240, height: 160)
        #expect(note.phase == .open)
        #expect(!note.needsReview(at: due.addingTimeInterval(-0.01)))
        #expect(note.needsReview(at: due))
        for phase in [Phase.waiting, .archived, .done] {
            note.phase = phase
            #expect(!note.needsReview(at: due))
        }
        note.phase = .open
        note.touched = due
        #expect(!note.needsReview(at: due))
    }
}
