import NoteCore
import SwiftUI

struct ShareForm: View {
    let model: Notebook
    let note: Note
    @Environment(\.dismiss) private var dismiss
    @State private var identifier = ""
    @State private var error: String?

    var body: some View {
        let linking = model.access.includes(note)
        VStack(alignment: .leading, spacing: 12) {
            Text(linking ? "Link to workspace" : "Share this note?").font(.headline)
            Text(
                linking
                    ? "Paste a workspace ID to connect this note to an existing project. Its title and steps stay the same."
                    : "Connected MCP clients can read and edit this note, its steps and its outcome."
            )
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if linking {
                TextField("personal/example", text: $identifier).textFieldStyle(.roundedBorder)
            }
            if let error { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                let value = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
                Button(linking ? "Link" : "Share") {
                    do {
                        try model.share(note.id, key: linking ? value : note.effortKey)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.connected || (linking && (value.isEmpty || value == note.effortKey)))
            }
        }.padding(18).frame(width: 310)
    }
}
