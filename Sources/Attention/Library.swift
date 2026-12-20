import NoteCore
import SwiftUI

struct Entry: Identifiable {
    let id: UUID
    let note: Note
    let date: Date
    var isSnapshot = false
    var label: String {
        switch note.phase {
        case .open: "Open"
        case .waiting: "Returns"
        case .archived: "Archived"
        case .done: "Done"
        }
    }
}

extension Notebook {
    var entries: [Entry] {
        let filter = library.filter
        let query = library.query
        var items = book.notes.compactMap { note -> Entry? in
            guard note.phase != .done || filter == .shared, !note.isEmpty, note.matches(query) else { return nil }
            switch filter {
            case .shared where !access.includes(note): return nil
            case .open where note.phase != .open, .waiting where note.phase != .waiting,
                .archived where note.phase != .archived, .done:
                return nil
            case .review where !note.needsReview(at: now): return nil
            default: return Entry(id: note.id, note: note, date: note.returnAt ?? note.touched)
            }
        }
        if filter == .done || filter == .all {
            items += book.history.filter { $0.note.matches(query) }.map {
                Entry(id: $0.id, note: $0.note, date: $0.date, isSnapshot: true)
            }
        }
        return items.sorted {
            if filter == .all || filter == .open || filter == .shared, let key = book.currentEffortID {
                let lhs = !$0.isSnapshot && $0.note.effortKey == key
                let rhs = !$1.isSnapshot && $1.note.effortKey == key
                if lhs != rhs { return lhs }
            }
            if filter == .waiting || filter == .review { return $0.date < $1.date }
            return $0.date > $1.date
        }
    }
}

struct Library: View {
    @Bindable var model: Notebook
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SaveIssue(model: model)
            HStack(spacing: 14) {
                TextField("Search notes, steps and decisions", text: $model.library.query)
                    .textFieldStyle(.roundedBorder).font(.system(size: 15))
                    .focused($searching).controlSize(.large)
                    .onSubmit { if let first = model.entries.first { model.library.selected = first.id } }
                ArrangeMenu(model: model)
                    .labelStyle(.iconOnly).menuIndicator(.hidden).fixedSize()
                    .help("Arrange notes").accessibilityLabel("Arrange notes")
                Button("New note", systemImage: "plus") { model.newNote() }
                    .disabled(model.locked)
            }
            Picker("Show", selection: $model.library.filter) {
                ForEach(
                    Shelf.allCases.filter {
                        $0 != .shared || (model.connected && !model.access.allPersonal)
                            || model.library.filter == .shared
                    }
                ) { shelf in
                    Text(shelf == .review && model.reviewCount > 0 ? "Review (\(model.reviewCount))" : shelf.rawValue)
                        .tag(shelf)
                }
            }.pickerStyle(.segmented).labelsHidden()
            let entries = model.entries
            if let entry = entries.first(where: { $0.id == model.library.selected }) ?? entries.first {
                HStack(spacing: 0) {
                    List(entries, selection: $model.library.selected) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.note.displayTitle).font(.system(size: 14, weight: .medium)).lineLimit(2)
                            let current = !row.isSnapshot && row.note.effortKey == model.book.currentEffortID
                            Text(
                                "\(current ? "Current" : row.label) · \(row.date.formatted(date: .abbreviated, time: .shortened))"
                            )
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        }.padding(.vertical, 6).tag(row.id)
                    }
                    .listStyle(.sidebar).scrollContentBackground(.hidden).frame(width: 272)
                    Divider()
                    EntryDetail(model: model, entry: entry).id(entry.id).padding(.leading, 20).padding(.trailing, 2)
                }
                .onChange(of: entries.map(\.id), initial: true) { _, _ in
                    if model.library.selected != entry.id { model.library.selected = entry.id }
                }
            } else {
                VStack(spacing: 12) {
                    Text(emptyMessage).font(.title3)
                    if !model.library.query.isEmpty {
                        Button("Clear search") { model.library.query = "" }
                    } else if model.library.filter != .all {
                        Button("All notes") { model.library.filter = .all }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20).padding(.top, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: model.library.token, initial: true) { _, _ in
            Task { @MainActor in searching = true }
        }
        .onExitCommand {
            if model.library.query.isEmpty { NSApp.keyWindow?.orderOut(nil) } else { model.library.query = "" }
        }
    }

    var emptyMessage: String {
        if model.locked { return "Notes unavailable" }
        if !model.library.query.isEmpty { return "No matching notes" }
        switch model.library.filter {
        case .all: return "Your notes will appear here."
        case .open: return "No open notes"
        case .shared: return "Choose Share with MCP… on a note to see it here."
        case .waiting: return "Nothing waiting"
        case .review: return "No notes untouched for 2 days"
        case .done: return "No resolved notes yet"
        case .archived: return "No archived notes"
        }
    }
}

struct EntryDetail: View {
    let model: Notebook
    let entry: Entry
    @State private var copied = false
    var note: Note { entry.note }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text(note.displayTitle).font(.system(size: 21, weight: .semibold, design: .rounded))
                    if model.connected, let live = model.note(note.id), !entry.isSnapshot || live.phase == .done {
                        let included = model.access.includes(live)
                        HStack {
                            Label(included ? "Available to MCP" : "Private", systemImage: included ? "link" : "lock")
                            Spacer()
                            Button(included ? "Make private" : "Share with MCP") {
                                try? model.share(live.id, key: included ? nil : live.effortKey)
                            }.controlSize(.small)
                        }.font(.callout).foregroundStyle(.secondary)
                    }
                    if !note.outcome.isEmpty {
                        Label(note.outcome, systemImage: "checkmark.circle").fontWeight(.medium)
                    }
                    if !note.detail.isEmpty && note.detail != note.displayTitle { Text(note.detail) }
                    if !note.blocker.isEmpty {
                        Label(note.blocker, systemImage: "clock.arrow.circlepath")
                    }
                    ForEach(note.steps) { step in
                        Label(step.text, systemImage: step.checked ? "checkmark.circle.fill" : "circle")
                            .strikethrough(step.checked)
                    }
                }.font(.system(size: 15))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled).padding(.top, 6)
            }.scrollBounceBehavior(.basedOnSize)
            Divider()
            HStack {
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    copyNote(note)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                }
                Spacer()
                if !entry.isSnapshot {
                    if note.needsReview(at: model.now) { Button("Keep") { model.keep(note.id) } }
                    if note.phase == .open || note.phase == .waiting { Button("Archive") { model.archive(note.id) } }
                }
                if let live = model.note(note.id) {
                    Button(live.phase == .open ? "Show note" : live.phase == .waiting ? "Resume" : "Reopen") {
                        model.resume(note.id)
                    }.buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
