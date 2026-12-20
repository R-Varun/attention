import Foundation

extension Book {
    public mutating func wait(_ id: UUID, reason: String, until: Date, now: Date) {
        let reason = reason.trimmedNoteText
        guard !reason.isEmpty, until > now,
            let index = notes.firstIndex(where: { $0.id == id }),
            notes[index].phase == .open
        else { return }

        transition(index, to: .waiting, now: now)
        notes[index].blocker = reason
        notes[index].returnAt = until
    }

    public mutating func resume(_ id: UUID, now: Date) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
            notes[index].phase != .open
        else { return }
        transition(index, to: .open, now: now)
    }

    public mutating func archive(_ id: UUID, now: Date) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
            notes[index].phase == .open || notes[index].phase == .waiting,
            !notes[index].isEmpty
        else { return }
        transition(index, to: .archived, now: now)
    }

    public mutating func resolve(_ id: UUID, outcome: String, now: Date) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
            notes[index].phase == .open || notes[index].phase == .waiting
        else { return }
        var completed = notes[index]
        completed.outcome = outcome.trimmedNoteText
        guard !completed.isEmpty else { return }
        notes[index] = completed
        transition(index, to: .done, now: now)

        // The wall clock can move backwards between resolutions.
        let insertion = history.firstIndex { $0.date <= now } ?? history.endIndex
        history.insert(Completion(note: notes[index], date: now), at: insertion)
    }

    @discardableResult
    public mutating func wakeDue(at now: Date) -> [UUID] {
        var waking: [UUID] = []
        for index in notes.indices {
            guard notes[index].phase == .waiting,
                let deadline = notes[index].returnAt, deadline <= now
            else { continue }
            transition(index, to: .open, now: now)
            waking.append(notes[index].id)
        }
        return waking
    }

    private mutating func transition(_ index: Int, to phase: Phase, now: Date) {
        if phase != .open && currentEffortID == notes[index].effortKey { currentEffortID = nil }
        if phase == .open {
            notes[index].folded = false
            if notes[index].phase == .done { notes[index].outcome = "" }
        } else if session?.noteID == notes[index].id {
            session = nil
        }
        notes[index].phase = phase
        notes[index].touched = now
        notes[index].returnAt = nil
    }
}
