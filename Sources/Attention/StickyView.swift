import AppKit
import NoteCore
import SwiftUI

struct StickyView: View {
    let model: Notebook
    let id: UUID
    enum Field: Hashable {
        case title, detail
        case step(UUID)
        case draft
    }
    @FocusState private var focus: Field?
    @Environment(\.colorScheme) private var appearance
    @State private var draftID: UUID?
    private var stepDraft: String {
        model.note(id)?.steps.first(where: { $0.id == draftID })?.text ?? ""
    }

    private var draftText: Binding<String> {
        Binding(
            get: { stepDraft },
            set: { text in
                if text.contains(where: \.isNewline) {
                    let parsed = Step.parse(text)
                    model.edit(id) { note in
                        note.steps.removeAll { $0.id == draftID }
                        note.steps += parsed
                    }
                    draftID = nil
                } else {
                    model.edit(id) { note in
                        if let i = note.steps.firstIndex(where: { $0.id == draftID }) {
                            if text.isEmpty {
                                note.steps.remove(at: i)
                                draftID = nil
                            } else {
                                note.steps[i].text = text
                            }
                        } else if !text.isEmpty {
                            let step = Step(text)
                            draftID = step.id
                            note.steps.append(step)
                        }
                    }
                }
            })
    }
    var accent: Color {
        let tint = model.note(id)?.tint ?? .honey
        return appearance == .dark ? tint.wash : tint.ink
    }
    @State private var waiting = false
    @State private var sharing = false
    @State private var resolving = false
    @State private var copied = false
    @State private var copiedTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if let note = model.note(id) {
                let folded = model.desktop.isFolded(note)
                VStack(spacing: 0) {
                    header(note, folded: folded)
                    if !folded {
                        SaveIssue(model: model).padding(.horizontal, 18)
                        editor(note)
                        footer(note)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .tint(accent)
                .background {
                    if !model.clickThrough { Glass(tint: note.tint, folded: folded) }
                }
                // Keep the editor laid out so scrolling, fitting and grid positions stay stable.
                .opacity(model.clickThrough ? 0 : 1)
                .accessibilityHidden(model.clickThrough)
                .overlay(alignment: .topLeading) {
                    // Even long titles leave the browser's rightmost controls visible.
                    if model.clickThrough { passiveTitle(note).padding(.trailing, 64) }
                }
                .onChange(of: model.clickThrough) { _, passive in
                    if passive {
                        waiting = false
                        resolving = false
                        sharing = false
                        focus = nil
                    }
                }
                .onChange(of: folded) { _, compact in
                    if compact {
                        commitDraft()
                        focus = nil
                    }
                }
                .onChange(of: model.requestedEditor, initial: true) { _, request in
                    if request == id {
                        Task { @MainActor in
                            guard !model.clickThrough, model.requestedEditor == id else { return }
                            focus = .title
                            model.requestedEditor = nil
                        }
                    }
                }
                .onAppear {
                    model.advance[id] = {
                        guard !waiting && !resolving && !sharing else { return false }
                        switch focus {
                        case .title: focus = .detail
                        case .detail, .step: focus = .draft
                        case .draft, nil: return false
                        }
                        return true
                    }
                }
                .onDisappear { model.advance.removeValue(forKey: id) }
                .onExitCommand {
                    if note.isEmpty { model.discardBlank(id) } else { focus = nil }
                }
                .onChange(of: focus) { old, new in
                    if old == .draft, new != .draft { commitDraft() }
                }
            }
        }
    }

    private func passiveTitle(_ note: Note) -> some View {
        let current = note.effortKey == model.book.currentEffortID
        return HStack(spacing: 8) {
            Image(systemName: current ? "scope" : "cursorarrow")
                .foregroundStyle(accent)
                .accessibilityLabel(current ? "Current note" : "Click through")
            Text(note.displayTitle).lineLimit(1)
            if let session = model.book.session, session.noteID == id {
                Text(session.clock(at: model.now)).monospacedDigit().fixedSize()
            }
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .padding(.horizontal, 13).frame(height: 34)
        .background(note.tint.wash.opacity(0.18), in: Capsule())
        .background(Color(nsColor: .windowBackgroundColor), in: Capsule())
        .overlay(Capsule().strokeBorder(accent.opacity(0.22)))
        .opacity(reduceTransparency ? 1 : 0.72)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }

    // Keep the toggle in one fixed slot so a second click reverses the first.
    private func header(_ note: Note, folded: Bool) -> some View {
        HStack(spacing: 1) {
            IconKey(folded ? "chevron.down" : "chevron.up", folded ? "Expand note" : "Fold note (⇧⌘M)", action: fold)
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .accessibilityIdentifier("note.fold")
            if folded {
                compact(note).padding(.leading, 7)
            } else {
                toolbar(note)
            }
        }
        .frame(height: 30).padding(.leading, 11).padding(.trailing, folded ? 16 : 11).padding(.top, 8)
    }

    func compact(_ note: Note) -> some View {
        HStack(spacing: 8) {
            if note.effortKey == model.book.currentEffortID {
                Image(systemName: "scope").foregroundStyle(accent).accessibilityLabel("Current note")
            } else if model.connected && model.access.allPersonal && !model.access.includes(note) {
                Image(systemName: "lock").foregroundStyle(.secondary).accessibilityLabel("Private")
            }
            Text(note.displayTitle).font(.system(size: 15, weight: .semibold))
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                .overlay { DragArea(doubleClick: fold) }
            if let session = model.book.session, session.noteID == id {
                Button(session.clock(at: model.now), action: fold)
                    .font(.system(size: 14, weight: .medium).monospacedDigit()).buttonStyle(.plain)
            } else if !note.steps.isEmpty {
                Text("\(note.steps.filter(\.checked).count)/\(note.steps.count)").monospacedDigit()
            }
        }
        .contextMenu { ArrangeMenu(model: model, source: id) }
    }

    func toolbar(_ note: Note) -> some View {
        HStack(spacing: 1) {
            IconKey(note.pinned ? "pin.fill" : "pin", note.pinned ? "Unpin" : "Keep on top") {
                model.edit(id, content: false) { $0.pinned.toggle() }
                model.changed()
            }
            .foregroundStyle(note.pinned ? accent : Color.primary)
            .accessibilityIdentifier("note.pin")
            DragArea(doubleClick: fold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    let current = note.effortKey == model.book.currentEffortID
                    let included = model.access.includes(note)
                    if current || (model.connected && included != model.access.allPersonal) {
                        Label(
                            current ? "Current" : included ? "Shared" : "Private",
                            systemImage: model.connected && !included ? "lock" : current ? "scope" : "link"
                        )
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(current ? accent : .secondary)
                        .lineLimit(1).allowsHitTesting(false)
                    } else if model.sampleMode {
                        Text("Sample data").font(.system(size: 12)).foregroundStyle(.secondary).allowsHitTesting(
                            false)
                    }
                }
                .help("Drag to move or double-click to fold")
            IconKey("magnifyingglass", "Find notes (⌘F)") { model.find() }
            IconKey("plus", "New note (⌘N)") { model.newNote() }
            Menu {
                ForEach(Tint.allCases, id: \.self) { tint in
                    Button {
                        model.edit(id, content: false) { $0.tint = tint }
                    } label: {
                        Label(
                            tint.rawValue.capitalized,
                            systemImage: tint == note.tint ? "checkmark.circle.fill" : "circle.fill"
                        )
                        .foregroundStyle(tint.wash)
                    }
                }
                Divider()
                Button("Copy as Markdown", systemImage: "doc.on.doc") {
                    commitDraft()
                    if let value = model.note(id) { copyNote(value) }
                    copiedTask?.cancel()
                    copied = true
                    copiedTask = Task {
                        do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
                        copied = false
                    }
                }.keyboardShortcut("c", modifiers: [.command, .shift]).disabled(note.isEmpty)
                Button("Paste as steps", systemImage: "checklist") { pasteSteps() }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                Button("Fit to content", systemImage: "arrow.up.and.down") { model.autoFit(id) }
                Button("Center on screen", systemImage: "scope") { model.centerNote(id) }
                ArrangeMenu(model: model, source: id)
                Button("Click through all notes", systemImage: "cursorarrow") { model.toggleClickThrough() }
                Divider()
                Button(
                    note.effortKey == model.book.currentEffortID ? "Clear current" : "Make current",
                    systemImage: "scope"
                ) {
                    model.toggleCurrent(id)
                }.disabled(note.isEmpty)
                if model.connected {
                    if model.access.includes(note) {
                        Button("Make private", systemImage: "lock") { try? model.share(id, key: nil) }
                        Menu("Workspace", systemImage: "link") {
                            Button("Copy note ID") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(note.effortKey, forType: .string)
                            }
                            Button("Link to workspace…") { sharing = true }.disabled(note.isEmpty)
                        }
                    } else {
                        Button("Share with MCP…", systemImage: "link") { sharing = true }
                            .disabled(note.isEmpty)
                    }
                }
                Divider()
                Button(note.isEmpty ? "Discard blank note" : "Archive note", systemImage: "archivebox") {
                    model.archive(id)
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
                    .frame(width: 30, height: 28).contentShape(Rectangle())
            }
            .tint(.primary)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Note options").help("Note options")
            .popover(isPresented: $sharing) { ShareForm(model: model, note: note) }
        }
        .foregroundStyle(.primary.opacity(0.80))
    }

    func editor(_ note: Note) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextField(
                        "What needs your attention?", text: model.bind(id, \.title, fallback: ""), axis: .vertical
                    )
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .focused($focus, equals: .title)
                    .onSubmit { focus = .detail }
                    .accessibilityLabel("Note title")
                    .id(Field.title)
                    if !note.blocker.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.uturn.backward")
                            Text(note.blocker).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            IconKey("xmark", "Clear waiting reason") { model.edit(id) { $0.blocker = "" } }
                        }.font(.callout).padding(.top, 4)
                    }
                    if note.needsReview(at: model.now) {
                        HStack {
                            Label("Review", systemImage: "clock.arrow.circlepath")
                            Spacer()
                            Button("Keep") { model.keep(id) }
                            Button("Archive") { model.archive(id) }
                        }.controlSize(.small).padding(.top, 6)
                    }
                    TextField("Add context", text: model.bind(id, \.detail, fallback: ""), axis: .vertical)
                        .font(.system(size: 15)).lineSpacing(2).foregroundStyle(.primary.opacity(0.87))
                        .focused($focus, equals: .detail)
                        .padding(.top, 6).padding(.bottom, 10)
                        .accessibilityLabel("Context").id(Field.detail)
                    ForEach(note.steps.filter { $0.id != draftID }) { step in
                        stepRow(step)
                            .id(Field.step(step.id))
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "plus").frame(width: 18)
                            .foregroundStyle(.secondary).onTapGesture { focus = .draft }
                        TextField("Add step", text: draftText)
                            .focused($focus, equals: .draft)
                            .onSubmit {
                                commitDraft()
                                focus = .draft
                                Task { @MainActor in reader.scrollTo(Field.draft, anchor: .bottom) }
                            }
                    }
                    .id(Field.draft)
                    .frame(minHeight: 27)
                }
                .textFieldStyle(.plain).font(.system(size: 15))
                .padding(.horizontal, 20).padding(.top, 7).padding(.bottom, 12)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { height in
                    Task { @MainActor in model.fit(id, height + 94) }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: focus) { _, next in
                if let next { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { reader.scrollTo(next) } }
            }
        }
    }

    private func stepRow(_ step: Step) -> some View {
        let text = Binding<String>(
            get: {
                model.note(id)?.steps.first(where: { $0.id == step.id })?.text ?? step.text
            },
            set: { value in
                model.edit(id) { note in
                    if let i = note.steps.firstIndex(where: { $0.id == step.id }) { note.steps[i].text = value }
                }
            })
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button {
                model.edit(id) { note in
                    if let i = note.steps.firstIndex(where: { $0.id == step.id }) { note.steps[i].checked.toggle() }
                }
            } label: {
                Image(systemName: step.checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17, weight: .regular))
                    .frame(width: 18, height: 25)
                    .foregroundStyle(step.checked ? accent : Color.primary.opacity(0.78))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain).accessibilityLabel(step.checked ? "Uncheck \(step.text)" : "Check \(step.text)")
            TextField("Step", text: text, axis: .vertical)
                .focused($focus, equals: .step(step.id))
                .strikethrough(step.checked && focus != .step(step.id))
                .foregroundStyle(.primary.opacity(step.checked ? 0.58 : 1))
                .onSubmit { focus = .draft }
            if focus == .step(step.id) {
                Button {
                    remove(step)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.plain).accessibilityLabel("Remove step")
            }
        }
        .frame(minHeight: 27)
        .contextMenu {
            Button("Move up") { move(step, by: -1) }.disabled(model.note(id)?.steps.first?.id == step.id)
            Button("Move down") { move(step, by: 1) }.disabled(model.note(id)?.steps.last?.id == step.id)
            Button("Remove step") { remove(step) }
        }
    }

    func footer(_ note: Note) -> some View {
        VStack(spacing: 0) {
            Divider().padding(.horizontal, 17)
            HStack(spacing: 12) {
                if copied {
                    Label("Copied", systemImage: "checkmark").font(.callout)
                } else {
                    FocusTimer(model: model, id: id)
                        .disabled(note.isEmpty && stepDraft.isEmpty)
                }
                Spacer(minLength: 0)
                Button {
                    commitDraft()
                    waiting = true
                } label: {
                    Label("Wait", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(.plain)
                .keyboardShortcut("w", modifiers: [.command, .shift]).help("Wait (⇧⌘W)")
                .popover(isPresented: $waiting, arrowEdge: .bottom) {
                    WaitForm(model: model, note: note)
                }
                .disabled(note.isEmpty && stepDraft.isEmpty)
                Button {
                    commitDraft()
                    resolving = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark").fontWeight(.bold)
                        Text("Resolve")
                    }
                    .padding(.horizontal, 12).frame(height: 31)
                    .foregroundStyle(appearance == .dark ? Color(white: 0.1) : .white)
                    .background(
                        appearance == .dark ? note.tint.wash : Color.primary,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: .command).help("Resolve (⌘Return)")
                .popover(isPresented: $resolving, arrowEdge: .bottom) {
                    ResolveForm(model: model, note: note)
                }
                .disabled(note.isEmpty && stepDraft.isEmpty)
            }.font(.system(size: 13, weight: .medium))
                .padding(.leading, 19).padding(.trailing, 14).frame(height: 55)
        }
    }

    func fold() {
        commitDraft()
        focus = nil
        model.toggleFold(id)
    }

    func move(_ step: Step, by delta: Int) {
        model.edit(id) { note in
            guard let i = note.steps.firstIndex(where: { $0.id == step.id }), note.steps.indices.contains(i + delta)
            else { return }
            note.steps.swapAt(i, i + delta)
        }
    }

    func remove(_ step: Step) {
        model.edit(id) { $0.steps.removeAll { $0.id == step.id } }
    }

    func commitDraft() {
        guard let draftID else { return }
        let parsed = Step.parse(stepDraft)
        model.edit(id) { note in
            guard let i = note.steps.firstIndex(where: { $0.id == draftID }) else { return }
            note.steps.replaceSubrange(i...i, with: parsed)
        }
        self.draftID = nil
    }

    func pasteSteps() {
        commitDraft()
        if let text = NSPasteboard.general.string(forType: .string) {
            model.edit(id) { $0.steps += Step.parse(text) }
        }
        focus = .draft
    }
}
