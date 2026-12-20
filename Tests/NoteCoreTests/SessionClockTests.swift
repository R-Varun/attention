import Foundation
import NoteCore
import Testing

struct SessionClockTests {
    @Test(arguments: [false, true])
    func clockSupportsSleepPauseAndRepeatedCalls(isBreak: Bool) {
        let start = Date(timeIntervalSinceReferenceDate: 2_000)
        let duration = isBreak ? 300 : 1500
        var timer = Session(noteID: UUID(), isBreak: isBreak, duration: duration, now: start)
        let pause = start.addingTimeInterval(12.2)
        let later = start.addingTimeInterval(24 * 3600)
        #expect(timer.remaining(at: start.addingTimeInterval(-60)) == duration)
        #expect(timer.remaining(at: pause) == duration - 12)
        timer.pause(at: pause)
        #expect(timer.deadline == nil)
        timer.pause(at: later)
        #expect(timer.pausedSeconds == duration - 12)
        #expect(timer.remaining(at: later) == duration - 12)
        timer.resume(at: later)
        let expiry = later.addingTimeInterval(Double(duration - 12))
        #expect(timer.deadline == expiry)
        #expect(timer.pausedSeconds == nil)
        timer.resume(at: expiry)
        #expect(timer.remaining(at: expiry.addingTimeInterval(-0.01)) == 1)
        #expect(timer.remaining(at: expiry) == 0)
        #expect(timer.remaining(at: expiry.addingTimeInterval(86_400)) == 0)
        #expect(timer.isBreak == isBreak)
    }
}
