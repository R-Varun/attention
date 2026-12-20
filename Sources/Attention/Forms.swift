import NoteCore
import SwiftUI

struct WaitForm: View {
    let model: Notebook
    let note: Note
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var date = Date.now.addingTimeInterval(15 * 60)
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Waiting for").font(.headline)
            TextField("A reply, a result, a decision", text: $reason)
                .textFieldStyle(.roundedBorder).focused($editing).onSubmit(save)
            DatePicker("Bring back", selection: $date, in: Date.now...)
            HStack {
                Button("15 min") { date = Date.now.addingTimeInterval(900) }
                Button("1 hour") { date = Date.now.addingTimeInterval(3600) }
                Button("Tomorrow") {
                    let calendar = Calendar.current
                    let day = calendar.date(byAdding: .day, value: 1, to: .now) ?? .now
                    date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
                }
            }.controlSize(.small)
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Set aside", action: save).keyboardShortcut(.defaultAction)
                    .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date <= model.now)
            }
        }.padding(18).frame(width: 312)
            .onAppear {
                reason = note.blocker
                editing = true
            }
    }

    private func save() {
        guard date > Date.now, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        dismiss()
        model.wait(note.id, for: reason, until: date)
    }
}

struct ResolveForm: View {
    let model: Notebook
    let note: Note
    @Environment(\.dismiss) private var dismiss
    @State private var outcome = ""
    @FocusState private var editing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Resolve note").font(.headline)
            TextField("What did you decide? (optional)", text: $outcome)
                .textFieldStyle(.roundedBorder).focused($editing).onSubmit(save)
            let count = note.steps.filter { !$0.checked }.count
            if count > 0 {
                Text("\(count) unchecked \(count == 1 ? "step" : "steps") will stay in history.").foregroundStyle(
                    .secondary)
            }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Mark done", action: save).keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: 300)
            .onAppear { editing = true }
    }

    private func save() {
        dismiss()
        model.resolve(note.id, outcome: outcome)
    }
}

struct FocusTimer: View {
    let model: Notebook
    let id: UUID
    @State private var replace = false
    @State private var minutes = 25
    @State private var isBreak = false

    private func choose(_ length: Int, breakTime: Bool = false) {
        minutes = length
        isBreak = breakTime
        if let other = model.book.session, other.remaining(at: model.now) > 0 {
            replace = true
        } else {
            model.start(id, minutes: length, isBreak: breakTime)
        }
    }

    var body: some View {
        if let session = model.book.session, session.noteID == id {
            let seconds = session.remaining(at: model.now)
            HStack(spacing: 5) {
                if seconds > 0 {
                    let paused = session.pausedSeconds != nil
                    Button(action: model.pauseOrResume) {
                        HStack(spacing: 5) {
                            Image(systemName: paused ? "play.fill" : "pause.fill").font(.system(size: 12))
                            if session.isBreak { Image(systemName: "cup.and.saucer") }
                            Text(session.clock(at: model.now)).monospacedDigit()
                        }.fixedSize()
                    }.buttonStyle(.plain).help(paused ? "Resume" : "Pause")
                } else {
                    Button(session.isBreak ? "Focus" : "Break 5m") {
                        model.start(id, minutes: session.isBreak ? 25 : 5, isBreak: !session.isBreak)
                    }.buttonStyle(.plain)
                }
                Button(action: model.stop) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 18, height: 24)
                }.buttonStyle(.plain).help("Stop timer").accessibilityLabel("Stop timer")
            }
        } else {
            Button {
                choose(25)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "timer").font(.system(size: 15))
                    Text("25 min")
                }
            }.buttonStyle(.plain).help("Start a 25 minute focus timer")
                .confirmationDialog("Stop the timer on the other note?", isPresented: $replace) {
                    Button("Switch timer") { model.start(id, minutes: minutes, isBreak: isBreak) }
                    Button("Cancel", role: .cancel) {}
                }.contextMenu {
                    ForEach([10, 25, 45], id: \.self) { minutes in
                        Button("Focus for \(minutes) minutes") { choose(minutes) }
                    }
                    Button("Take a 5 minute break") { choose(5, breakTime: true) }
                }.disabled(model.note(id)?.isEmpty == true)
        }
    }
}
