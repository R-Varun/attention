import AppKit
import NoteCore
import SwiftUI

@MainActor @Observable
final class Notebook {
    private(set) var book: Book
    private(set) var issue: String?
    private(set) var locked = false
    var sampleMode: Bool { file == nil }
    private(set) var clickThrough = false
    var hidden = false {
        didSet { if hidden != oldValue { visibilityChanged(hidden) } }
    }
    @ObservationIgnored var visibilityChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var scheduleChanged: () -> Void = {}
    var shortcutIssue = false
    var connected = false
    let desktop = NoteDesktop()
    var access = NoteAccess() {
        didSet {
            guard let defaults = accessDefaults else { return }
            defaults.set(access.allPersonal, forKey: "mcpAllPersonal")
            defaults.set(access.overrides, forKey: "mcpNoteAccess")
        }
    }
    @ObservationIgnored private var accessDefaults: UserDefaults?
    var now = Date()
    var library = LibrarySelection()
    var requestedEditor: UUID?
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored var showNote: (UUID) -> Void = { _ in }
    @ObservationIgnored var showLibrary: () -> Void = {}
    @ObservationIgnored var advance: [UUID: () -> Bool] = [:]
    @ObservationIgnored var fit: (UUID, CGFloat?) -> Void = { _, _ in }
    @ObservationIgnored var centerNote: (UUID) -> Void = { _ in }
    @ObservationIgnored private let file: BookFile?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var dirty = false

    init(url: URL?, sample: Book = Book()) {
        file = url.map { BookFile(url: $0) }
        book = sample
        do {
            if let file { book = try file.load() }
        } catch {
            locked = true
            issue = "Couldn’t open the notes file. The original is untouched."
        }
    }

    func restoreVisibility(using defaults: UserDefaults) {
        hidden = defaults.bool(forKey: "notesHidden")
        visibilityChanged = { defaults.set($0, forKey: "notesHidden") }
    }

    func restoreAccess(using defaults: UserDefaults) {
        access = NoteAccess(
            allPersonal: defaults.bool(forKey: "mcpAllPersonal"),
            overrides: defaults.dictionary(forKey: "mcpNoteAccess") as? [String: Bool] ?? [:])
        accessDefaults = defaults
    }

    func note(_ id: UUID) -> Note? { book.notes.first { $0.id == id } }
    var openNotes: [Note] { book.notes.filter { $0.phase == .open } }
    var reviewCount: Int { book.notes.filter { $0.needsReview(at: now) }.count }

    func edit(_ id: UUID, content: Bool = true, _ update: (inout Note) -> Void) {
        guard !locked, let i = book.notes.firstIndex(where: { $0.id == id && $0.phase == .open }) else { return }
        var value = book.notes[i]
        update(&value)
        guard value != book.notes[i] else { return }
        if content { value.touched = Date() }
        book.notes[i] = value
        scheduleSave()
        if content { scheduleChanged() }
    }

    func bind<Value>(_ id: UUID, _ path: WritableKeyPath<Note, Value>, fallback: Value) -> Binding<Value> {
        Binding(
            get: { self.note(id)?[keyPath: path] ?? fallback },
            set: { value in self.edit(id) { $0[keyPath: path] = value } })
    }

    func newNote(typing: Bool = true) {
        guard !locked else {
            find()
            return
        }
        let fresh: Note
        if let existing = openNotes.first(where: {
            $0.isEmpty && $0.effortID == nil && access.overrides[$0.id.uuidString] == nil
                && $0.effortKey != book.currentEffortID
        }) {
            fresh = existing
            edit(fresh.id, content: false) { $0.folded = false }
        } else {
            fresh = Note()
            book.notes.append(fresh)
        }
        present(fresh.id, edit: typing)
    }

    func present(_ id: UUID, edit: Bool = false) {
        clickThrough = false
        hidden = false
        if desktop.overflow.contains(id) || desktop.compact.contains(id) || edit {
            desktop.prioritize(id)
        }
        if edit { requestedEditor = id }
        changed()
        revealIfCrowded(id)
        showNote(id)
    }

    private func revealIfCrowded(_ id: UUID) {
        guard desktop.compact.contains(id) || desktop.overflow.contains(id) else { return }
        desktop.prioritize(id)
        changed()
    }

    func find(_ filter: Shelf = .all, selected: UUID? = nil) {
        library = LibrarySelection(filter: filter, selected: selected)
        showLibrary()
    }

    func discardBlank(_ id: UUID) {
        guard note(id)?.isEmpty == true else { return }
        if book.currentEffortID == note(id)?.effortKey { book.currentEffortID = nil }
        if let snapshot = book.history.first(where: { $0.note.id == id }) {
            if let i = book.notes.firstIndex(where: { $0.id == id }) {
                // A past completion cannot restore consent to share.
                book.notes[i] = snapshot.note
                book.notes[i].effortID = nil
                access.overrides[id.uuidString] = false
            }
        } else {
            book.notes.removeAll { $0.id == id }
            access.overrides.removeValue(forKey: id.uuidString)
        }
        if book.session?.noteID == id { book.session = nil }
        commit()
    }

    func wait(_ id: UUID, for reason: String, until: Date) {
        book.wait(id, reason: reason, until: until, now: Date())
        commit()
    }

    func resolve(_ id: UUID, outcome: String) {
        book.resolve(id, outcome: outcome, now: Date())
        commit()
    }

    func archive(_ id: UUID) {
        if note(id)?.isEmpty == true {
            discardBlank(id)
            return
        }
        book.archive(id, now: Date())
        commit()
    }

    func resume(_ id: UUID) {
        if note(id)?.phase != .open { book.resume(id, now: Date()) }
        edit(id, content: false) { $0.folded = false }
        commit()
        present(id)
    }

    func keep(_ id: UUID) {
        edit(id) { $0.touched = Date() }
    }

    func share(_ id: UUID, key: String?, current: Bool = false) throws {
        guard !locked, let note = note(id) else { throw EffortError.failed }
        let persistedBeforeSharing = book
        if let key, key != note.effortKey {
            try book.link(id, to: key)
        }
        access.overrides[id.uuidString] = key != nil
        if current, note.phase == .open, let key { book.currentEffortID = key }
        if book != persistedBeforeSharing { commit() }
    }

    func toggleCurrent(_ id: UUID) {
        guard !locked, let note = note(id), note.phase == .open, !note.isEmpty else { return }
        let key = note.effortKey
        book.currentEffortID = book.currentEffortID == key ? nil : key
        commit()
    }

    // Run on the main actor alongside typing. Acknowledge only after a successful write.
    func receive(_ request: CardRequest) throws -> CardResult {
        guard !locked else { throw EffortError.failed }
        var candidate = book
        let result = try candidate.apply(request, access: access)
        if candidate != book {
            if let file { try file.save(candidate) }
            pending?.cancel()
            pending = nil
            dirty = false
            issue = nil
            book = candidate
            changed()
        }
        return result
    }

    func autoFit(_ id: UUID) {
        edit(id, content: false) { $0.fitHeight = true }
        fit(id, nil)
    }

    func toggleFold(_ id: UUID) {
        guard let note = note(id) else { return }
        let expand = desktop.isFolded(note)
        if desktop.compact.contains(id) { desktop.prioritize(id) }
        edit(id, content: false) { $0.folded = !expand }
        changed()
        if expand { revealIfCrowded(id) }
    }

    var canToggleClickThrough: Bool { clickThrough || (!hidden && !openNotes.isEmpty) }

    func toggleClickThrough() {
        guard canToggleClickThrough else { return }
        clickThrough.toggle()
        if clickThrough { requestedEditor = nil }
        changed()
    }

    func toggleHidden() {
        hidden.toggle()
        changed()
    }

    func start(_ id: UUID, minutes: Int = 25, isBreak: Bool = false) {
        guard let note = note(id), !note.isEmpty, note.phase == .open else { return }
        now = Date()
        book.session = Session(noteID: id, isBreak: isBreak, duration: minutes * 60, now: now)
        commit()
    }

    func pauseOrResume() {
        now = Date()
        if book.session?.pausedSeconds == nil { book.session?.pause(at: now) } else { book.session?.resume(at: now) }
        commit()
    }

    func stop() {
        book.session = nil
        commit()
    }

    func tick(_ time: Date = Date(), allowSound: Bool = true) {
        let before = now
        now = time
        if let timer = book.session, timer.remaining(at: before) > 0, timer.remaining(at: now) == 0 {
            if allowSound && !hidden && !sampleMode { NSSound(named: "Tink")?.play() }
        }
        if book.notes.contains(where: { $0.phase == .waiting && ($0.returnAt ?? .distantFuture) <= time }),
            !book.wakeDue(at: time).isEmpty
        {
            commit()
        }
    }

    func retry() {
        if locked {
            do {
                guard let file else { return }
                book = try file.load()
                locked = false
                issue = nil
                tick()
                changed()
            } catch { return }
        } else {
            _ = flush()
        }
    }

    private func scheduleSave() {
        dirty = true
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
            _ = self?.flush()
        }
    }

    private func commit() {
        dirty = true
        _ = flush()
        changed()
    }

    @discardableResult func flush() -> Bool {
        guard !locked, dirty, let file else { return true }
        pending?.cancel()
        pending = nil
        do {
            try file.save(book)
            dirty = false
            issue = nil
            return true
        } catch {
            issue = "Couldn’t save. Changes are still here."
            if openNotes.isEmpty { showLibrary() }
            return false
        }
    }
}

enum Shelf: String, CaseIterable, Identifiable {
    case all = "All"
    case shared = "Shared"
    case open = "Open"
    case waiting = "Waiting"
    case review = "Review"
    case done = "Done"
    case archived = "Archived"
    var id: Self { self }
}

struct LibrarySelection {
    var filter: Shelf = .all
    var selected: UUID?
    var query = ""
    let token = UUID()
}

extension Session {
    func clock(at date: Date) -> String {
        let value = remaining(at: date)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

@MainActor func copyNote(_ note: Note) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(note.plainText, forType: .string)
}
