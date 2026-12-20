import Foundation

extension Session {
    public func remaining(at now: Date) -> Int {
        let limit = max(0, duration)
        if let pausedSeconds { return min(limit, max(0, pausedSeconds)) }
        guard let deadline else { return 0 }
        let seconds = deadline.timeIntervalSince(now).rounded(.up)
        guard seconds > 0 else { return 0 }
        guard seconds < Double(limit) else { return limit }
        return Int(seconds)
    }

    public mutating func pause(at now: Date) {
        guard deadline != nil, pausedSeconds == nil else { return }
        pausedSeconds = remaining(at: now)
        deadline = nil
    }

    public mutating func resume(at now: Date) {
        guard let pausedSeconds, deadline == nil else { return }
        deadline = now.addingTimeInterval(Double(pausedSeconds))
        self.pausedSeconds = nil
    }
}
