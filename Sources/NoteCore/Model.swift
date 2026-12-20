import Foundation

public enum Tint: String, Codable, CaseIterable, Sendable {
    case honey, mist, sage, iris
}

public struct Step: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var text: String
    public var checked: Bool
    public init(_ text: String, checked: Bool = false) {
        id = UUID()
        self.text = text
        self.checked = checked
    }
}

public struct Placement: Codable, Equatable, Sendable {
    public var x, top, width, height: Double
    public init(x: Double, top: Double, width: Double, height: Double) {
        self.x = x
        self.top = top
        self.width = width
        self.height = height
    }
}

public enum Phase: String, Codable, Sendable { case open, waiting, archived, done }

public struct Note: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title = ""
    public var effortID: String?
    public var detail = ""
    public var steps: [Step] = []
    public var blocker = ""
    public var returnAt: Date?
    public var outcome = ""
    public var phase: Phase = .open
    public var tint: Tint = .honey
    public var pinned = true
    public var folded = false
    public var placement: Placement?
    public var fitHeight: Bool?
    public let created: Date
    public var touched: Date
    public init(now: Date = Date()) {
        id = UUID()
        created = now
        touched = now
    }
}

public struct Completion: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let note: Note
    public let date: Date
    public init(note: Note, date: Date) {
        id = UUID()
        self.note = note
        self.date = date
    }
}

public struct Session: Codable, Equatable, Sendable {
    public var noteID: UUID
    public var isBreak: Bool
    public var duration: Int
    public var deadline: Date?
    public var pausedSeconds: Int?
    public init(noteID: UUID, isBreak: Bool, duration: Int, now: Date) {
        self.noteID = noteID
        self.isBreak = isBreak
        self.duration = duration
        deadline = now.addingTimeInterval(Double(duration))
    }
}

public struct Book: Codable, Equatable, Sendable {
    public var version = 1
    public var notes: [Note] = []
    public var currentEffortID: String?
    public var history: [Completion] = []
    public var session: Session?
    public init() {}
}
