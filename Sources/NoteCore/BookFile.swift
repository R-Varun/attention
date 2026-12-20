import Foundation

public struct BookFile: Sendable {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> Book {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A dangling link is an existing directory entry; preserve it for recovery.
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw error
            }
            return Book()
        }

        let book = try JSONDecoder().decode(Book.self, from: data)
        try book.validate()
        return book
    }

    public func save(_ book: Book) throws {
        try book.validate()
        var saved = book
        let resolvedIDs = Set(book.history.map { $0.note.id })
        saved.notes.removeAll { $0.phase == .open && $0.isEmpty && !resolvedIDs.contains($0.id) }
        if !saved.notes.contains(where: { $0.effortKey == saved.currentEffortID }) { saved.currentEffortID = nil }
        if let timer = saved.session, !saved.notes.contains(where: { $0.id == timer.noteID }) {
            saved.session = nil
        }

        let data = try JSONEncoder().encode(saved)
        // The app is the sole writer. Check the old file before each replacement
        // so saving from memory cannot erase unreadable or newer-schema data.
        _ = try load()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

private enum BookDataError: Error {
    case unsupportedVersion(Int)
    case invalidNotes, invalidHistory, invalidSession
}

extension Book {
    fileprivate func validate() throws {
        guard version == 1 else { throw BookDataError.unsupportedVersion(version) }
        let noteIDs = Set(notes.map(\.id))
        let effortIDs = notes.map(\.effortKey)
        guard Set(effortIDs).count == effortIDs.count, effortIDs.allSatisfy(Effort.validID),
            currentEffortID == nil || notes.contains(where: { $0.effortKey == currentEffortID && $0.phase == .open })
        else { throw BookDataError.invalidNotes }
        guard noteIDs.count == notes.count, notes.allSatisfy(\.hasValidFields) else {
            throw BookDataError.invalidNotes
        }

        var completionIDs = Set<UUID>()
        var resolvedIDs = Set<UUID>()
        var previousDate: Date?
        for completion in history {
            let note = completion.note
            guard completionIDs.insert(completion.id).inserted, noteIDs.contains(note.id),
                note.phase == .done, !note.isEmpty, note.hasValidFields,
                previousDate.map({ completion.date <= $0 }) ?? true
            else {
                throw BookDataError.invalidHistory
            }
            resolvedIDs.insert(note.id)
            previousDate = completion.date
        }
        guard notes.allSatisfy({ $0.phase != .done || resolvedIDs.contains($0.id) }) else {
            throw BookDataError.invalidHistory
        }

        if let session {
            guard notes.contains(where: { $0.id == session.noteID && $0.phase == .open }),
                session.duration > 0,
                (session.deadline == nil) != (session.pausedSeconds == nil)
            else {
                throw BookDataError.invalidSession
            }
            if let seconds = session.pausedSeconds, !(0...session.duration).contains(seconds) {
                throw BookDataError.invalidSession
            }
        }
    }
}

extension Note {
    fileprivate var hasValidFields: Bool {
        guard Set(steps.map(\.id)).count == steps.count else { return false }
        if phase == .waiting { return returnAt != nil && !blocker.trimmedNoteText.isEmpty }
        return returnAt == nil
    }
}
