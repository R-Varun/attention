import Foundation

/// Every sticky is an effort with a stable, owner-scoped key.
/// Step identities survive edits. No parallel copy of the user’s text or status.
public enum Effort {
    public static func validOwner(_ text: String) -> Bool {
        text.wholeMatch(of: /[a-z0-9][a-z0-9_-]{0,63}/) != nil
    }
    public static func validID(_ id: String) -> Bool {
        id.utf8.count <= 240 && id.wholeMatch(of: /[a-z0-9][a-z0-9_-]{0,63}(\/[A-Za-z0-9][A-Za-z0-9._-]*)+/) != nil
    }
    public static func owner(_ id: String) -> String { String(id.prefix { $0 != "/" }) }
}

public enum EffortError: String, Error, LocalizedError {
    case invalid = "Use a unique owner/name, a short title and nonempty steps."
    case conflict = "The card changed. Refresh it before editing again."
    case missing = "Choose a note that is available to this connection."
    case unavailable = "Open Attention and choose MCP access in its menu."
    case failed = "Changes could not be saved. Check Attention before retrying."
    case owner = "That effort belongs to another workspace."
    public var errorDescription: String? { rawValue }
}

extension Note {
    public var effortKey: String { effortID ?? "personal/\(id.uuidString.lowercased())" }

    // The timestamp is updated by local content edits, transitions and bridge edits.
    public var revision: String { "\(id.uuidString)-\(touched.timeIntervalSinceReferenceDate.bitPattern)" }
}

/// Local access policy, separate from identity. Never accepted in a tool request.
public struct NoteAccess: Sendable, Equatable {
    public var allPersonal: Bool
    public var overrides: [String: Bool]

    public init(allPersonal: Bool = false, overrides: [String: Bool] = [:]) {
        self.allPersonal = allPersonal
        self.overrides = overrides
    }

    public func includes(_ note: Note) -> Bool {
        overrides[note.id.uuidString] ?? (note.effortID != nil || allPersonal)
    }

    func allows(_ note: Note, owner: String) -> Bool {
        !note.isEmpty && Effort.owner(note.effortKey) == owner && includes(note)
    }
}

public struct CardRequest: Codable, Sendable {
    public enum Action: String, Codable, Sendable { case list, update, focus, wait, resume, resolve }
    public var action: Action
    public var owner: String
    public var id: String?
    public var revision: String?
    public var title: String?
    public var detail: String?
    public var steps: [String]?
    public var check: [UUID]?
    public var uncheck: [UUID]?
    public var previous: String?
    public var reason: String?
    public var minutes: Int?
    public var outcome: String?
    public var query: String?
    public var includeDone: Bool?
    public var currentOnly: Bool?
    public init(_ action: Action, owner: String) {
        self.action = action
        self.owner = owner
    }
}

public struct CardView: Encodable, Sendable {
    public let id, title, detail, revision: String
    public let steps: [Step]
    public let state: Phase
    public let updated: Date
    public let waitingFor: String?
    public let returnAt: Date?
    public let outcome: String?
    init?(_ note: Note, owner: String, access: NoteAccess) {
        guard access.allows(note, owner: owner) else { return nil }
        id = note.effortKey
        title = note.title
        detail = note.detail
        steps = note.steps.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        revision = note.revision
        state = note.phase
        updated = note.touched
        waitingFor = note.blocker.isEmpty ? nil : note.blocker
        returnAt = note.returnAt
        outcome = note.outcome.isEmpty ? nil : note.outcome
    }
}

public struct CardResult: Encodable, Sendable {
    public let current: String
    public let cards: [CardView]
    public let more: Bool
}

extension Book {
    public mutating func link(_ noteID: UUID, to key: String?, now: Date = Date()) throws {
        guard let i = notes.firstIndex(where: { $0.id == noteID }) else { throw EffortError.missing }
        if let key {
            guard !notes[i].isEmpty, Effort.validID(key),
                !notes.contains(where: { $0.effortKey == key && $0.id != noteID })
            else { throw EffortError.invalid }
        }
        let wasCurrent = notes[i].effortKey == currentEffortID
        notes[i].effortID = key
        if wasCurrent { currentEffortID = notes[i].effortKey }
        notes[i].touched = now
    }

    private func visibleCurrent(owner: String, access: NoteAccess) -> String {
        guard let key = currentEffortID,
            notes.contains(where: { $0.effortKey == key && access.allows($0, owner: owner) })
        else { return "" }
        return key
    }

    public mutating func apply(_ request: CardRequest, access: NoteAccess = NoteAccess(), now: Date = Date()) throws
        -> CardResult
    {
        let owner = request.owner
        guard Effort.validOwner(owner) else { throw EffortError.invalid }
        let current = visibleCurrent(owner: owner, access: access)
        if request.action == .list {
            let visible = notes.filter { note in
                guard access.allows(note, owner: owner) else { return false }
                let id = note.effortKey
                if request.currentOnly == true && id != current { return false }
                return (request.id == nil || request.id == id) && note.matches(request.query ?? "")
                    && (request.includeDone == true || request.id != nil || note.phase == .open
                        || note.phase == .waiting)
            }.sorted { lhs, rhs in
                if lhs.effortKey == current { return rhs.effortKey != current }
                if rhs.effortKey == current { return false }
                return lhs.touched > rhs.touched
            }
            return CardResult(
                current: current, cards: visible.prefix(24).compactMap { CardView($0, owner: owner, access: access) },
                more: visible.count > 24)
        }
        let key = request.id ?? ""
        if request.action == .focus {
            guard currentEffortID == nil || !current.isEmpty else { throw EffortError.owner }
            guard request.previous == current else { throw EffortError.conflict }
            if key.isEmpty {
                currentEffortID = nil
                return CardResult(current: "", cards: [], more: false)
            }
        }
        guard Effort.validID(key), Effort.owner(key) == owner else { throw EffortError.owner }
        let found = notes.firstIndex { $0.effortKey == key }
        if let found, !access.allows(notes[found], owner: owner) { throw EffortError.missing }
        var note = found.map { notes[$0] } ?? Note(now: now)
        guard request.revision == (found == nil ? "new" : note.revision) else { throw EffortError.conflict }
        if found == nil && request.action != .update { throw EffortError.missing }
        switch request.action {
        case .update:
            guard note.phase == .open else { throw EffortError.missing }
            if found == nil { note.effortID = key }
            if let title = request.title {
                guard title.count <= 500 else { throw EffortError.invalid }
                note.title = title
            }
            if let detail = request.detail {
                guard detail.count <= 8000 else { throw EffortError.invalid }
                note.detail = detail
            }
            let checks = Set(request.check ?? [])
            let unchecks = Set(request.uncheck ?? [])
            guard checks.isDisjoint(with: unchecks), checks.union(unchecks).isSubset(of: Set(note.steps.map(\.id))),
                (request.steps?.count ?? 0) <= 64
            else { throw EffortError.invalid }
            for i in note.steps.indices {
                let step = note.steps[i].id
                if checks.contains(step) || unchecks.contains(step) { note.steps[i].checked = checks.contains(step) }
            }
            for item in request.steps ?? [] {
                let text = item.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty, text.count <= 1000 else { throw EffortError.invalid }
                note.steps.append(Step(text))
            }
            guard !note.isEmpty else { throw EffortError.invalid }
            if let i = found {
                if note != notes[i] {
                    note.touched = now
                    notes[i] = note
                }
            } else {
                notes.append(note)
            }
        case .focus:
            guard note.phase == .open else { throw EffortError.missing }
            currentEffortID = key
        case .wait:
            guard note.phase == .open, let reason = request.reason,
                !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                reason.count <= 1000, let minutes = request.minutes, (1...525600).contains(minutes)
            else { throw EffortError.invalid }
            wait(note.id, reason: reason, until: now.addingTimeInterval(Double(minutes) * 60), now: now)
        case .resume:
            guard note.phase == .waiting else { throw EffortError.missing }
            resume(note.id, now: now)
        case .resolve:
            guard note.phase == .open || note.phase == .waiting, (request.outcome?.count ?? 0) <= 2000 else {
                throw EffortError.missing
            }
            resolve(note.id, outcome: request.outcome ?? "", now: now)
        case .list: break
        }
        let cards = notes.filter { $0.id == note.id }.compactMap { CardView($0, owner: owner, access: access) }
        return CardResult(
            current: visibleCurrent(owner: owner, access: access), cards: cards, more: false
        )
    }
}
