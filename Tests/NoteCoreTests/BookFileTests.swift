import Foundation
import NoteCore
import Testing

struct BookFileTests {
    let now = Date(timeIntervalSinceReferenceDate: 2_345.125)

    private func withStore(_ check: (BookFile, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("nested/book.json")
        try check(BookFile(url: url), url)
    }

    @Test func roundTripRestoresGeometryHistoryWaitsAndTimer() throws {
        try withStore { file, url in
            #expect(try file.load() == Book())
            #expect(!FileManager.default.fileExists(atPath: url.path))
            var first = Note(now: now)
            first.title = "Compare tile samples"
            first.tint = .iris
            first.pinned = false
            first.placement = Placement(x: -120, top: 390, width: 280, height: 240)
            first.steps = Step.parse("- [x] Inspect\n- [ ] Measure")
            var second = Note(now: now)
            second.detail = "Ask about finish"
            second.folded = true
            let due = now.addingTimeInterval(1200)
            var book = Book()
            book.notes = [first, second]
            book.resolve(first.id, outcome: "Try blue", now: now)
            book.resume(first.id, now: now)
            book.notes[0].title = "Review another color"
            book.wait(second.id, reason: "Waiting for samples", until: due, now: now)
            book.session = Session(noteID: first.id, isBreak: false, duration: 1500, now: now)
            try file.save(book)
            #expect(try file.load() == book)

            book.session?.pause(at: now.addingTimeInterval(25))
            try file.save(book)
            var restored = try file.load()
            #expect(restored == book)
            #expect(restored.history[0].note.title == first.title)
            #expect(restored.session?.remaining(at: due) == 1475)
            #expect(restored.wakeDue(at: due) == [second.id])
            try file.save(restored)
            var reopened = try file.load()
            #expect(reopened.wakeDue(at: due).isEmpty)
        }
    }

    @Test func skipsBlankDraftAndItsSessionButKeepsHistoryRestorable() throws {
        try withStore { file, _ in
            let draft = Note(now: now)
            let resolved = Note(now: now)
            var book = Book()
            book.notes = [draft, resolved]
            book.resolve(resolved.id, outcome: "Keep existing", now: now)
            book.resume(resolved.id, now: now)
            book.session = Session(noteID: draft.id, isBreak: true, duration: 300, now: now)
            try file.save(book)
            let restored = try file.load()
            #expect(restored.notes.map(\.id) == [resolved.id])
            #expect(restored.notes[0].isEmpty)
            #expect(restored.history == book.history)
            #expect(restored.session == nil)
            #expect(book.notes.count == 2)
            #expect(book.session != nil)
        }
    }

    @Test(arguments: [
        "", "{", "null", "{}", #"{"version":2,"notes":[],"history":[]}"#,
        #"{"version":1,"notes":[{"title":"Incomplete"}],"history":[]}"#,
    ])
    func protectsMalformedOrUnsupportedFiles(contents: String) throws {
        try withStore { file, url in
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            let original = Data(contents.utf8)
            try original.write(to: url)
            #expect(throws: (any Error).self) { try file.load() }
            #expect(throws: (any Error).self) { try file.save(Book()) }
            #expect(try Data(contentsOf: url) == original)
        }
    }

    @Test func rejectsInvalidModelDataOnReadAndWrite() throws {
        try withStore { file, url in
            var note = Note(now: now)
            note.title = "Compare the options"
            let step = Step("Look up dimensions")
            note.steps = [step]
            var good = Book()
            good.notes = [note]
            good.resolve(note.id, outcome: "Option A", now: now)
            good.resume(note.id, now: now)
            good.session = Session(noteID: note.id, isBreak: false, duration: 1500, now: now)
            try file.save(good)
            let original = try Data(contentsOf: url)

            let mutations: [(inout Book) -> Void] = [
                { $0.version = 99 },
                { $0.notes.append(note) },
                { $0.notes[0].steps.append(step) },
                { $0.notes[0].phase = .waiting },
                { $0.notes[0].returnAt = now },
                { $0.history.append($0.history[0]) },
                { $0.history.append(Completion(note: note, date: now)) },
                { $0.history.append(Completion(note: $0.history[0].note, date: now.addingTimeInterval(1))) },
                { $0.notes = [] },
                { $0.session?.noteID = UUID() },
                { $0.notes[0].phase = .archived },
                { $0.session?.pausedSeconds = 4 },
                { $0.session?.deadline = nil },
            ]
            for mutate in mutations {
                var invalid = good
                mutate(&invalid)
                #expect(throws: (any Error).self) { try file.save(invalid) }
                #expect(try Data(contentsOf: url) == original)

                let invalidData = try JSONEncoder().encode(invalid)
                try invalidData.write(to: url)
                #expect(throws: (any Error).self) { try file.load() }
                #expect(throws: (any Error).self) { try file.save(good) }
                #expect(try Data(contentsOf: url) == invalidData)
                try original.write(to: url)
            }
        }
    }

    @Test func failedEncodePreservesPreviousBookForRetry() throws {
        try withStore { file, _ in
            var note = Note(now: now)
            note.title = "Save a sample"
            var book = Book()
            book.notes = [note]
            try file.save(book)
            let saved = book
            book.notes[0].placement = Placement(x: .infinity, top: 150, width: 300, height: 200)
            #expect(throws: (any Error).self) { try file.save(book) }
            #expect(try file.load() == saved)
            book.notes[0].placement?.x = 200
            try file.save(book)
            #expect(try file.load() == book)
        }
    }

    @Test func directoryAndBrokenLinkAreNotMissingBooks() throws {
        try withStore { file, url in
            let manager = FileManager.default
            try manager.createDirectory(at: url, withIntermediateDirectories: true)
            #expect(throws: (any Error).self) { try file.load() }
            #expect(throws: (any Error).self) { try file.save(Book()) }
            try manager.removeItem(at: url)
            let target = url.deletingLastPathComponent().appendingPathComponent("gone")
            try manager.createSymbolicLink(at: url, withDestinationURL: target)
            #expect(throws: (any Error).self) { try file.load() }
            #expect(throws: (any Error).self) { try file.save(Book()) }
            #expect(try manager.destinationOfSymbolicLink(atPath: url.path) == target.path)
        }
    }
}
