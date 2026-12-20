import AppKit
import NoteCore
import SwiftUI

extension Tint {
    var ink: Color {
        switch self {
        case .honey: Color(red: 0.54, green: 0.31, blue: 0.025)
        case .mist: Color(red: 0.10, green: 0.32, blue: 0.59)
        case .sage: Color(red: 0.06, green: 0.36, blue: 0.26)
        case .iris: Color(red: 0.39, green: 0.24, blue: 0.61)
        }
    }

    var wash: Color {
        switch self {
        case .honey: Color(red: 1, green: 0.83, blue: 0.39)
        case .mist: Color(red: 0.60, green: 0.80, blue: 1)
        case .sage: Color(red: 0.51, green: 0.88, blue: 0.72)
        case .iris: Color(red: 0.78, green: 0.69, blue: 1)
        }
    }
}

struct Glass: View {
    var tint: Tint
    var folded: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: folded ? 15 : 21, style: .continuous)
        let dark = scheme == .dark
        ZStack {
            if opaque {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                Frost().clipShape(shape)
                shape.fill((dark ? Color(white: 0.07) : .white).opacity(dark ? 0.56 : 0.52))
            }
            shape.fill(tint.wash.opacity(dark ? 0.048 : 0.23))
            shape.strokeBorder(.white.opacity(dark ? 0.32 : 0.74), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

private struct Frost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.state = .active
        view.blendingMode = .behindWindow
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct IconKey: View {
    let symbol: String
    let label: String
    var action: () -> Void
    @State private var over = false

    init(_ symbol: String, _ label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 29, height: 28)
                .contentShape(Rectangle())
                .background(.primary.opacity(over ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct DragArea: NSViewRepresentable {
    var doubleClick: () -> Void
    final class Handle: NSView {
        var doubleClick: () -> Void = {}
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { doubleClick() } else { window?.performDrag(with: event) }
        }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.doubleClick = doubleClick }
}

struct SaveIssue: View {
    var model: Notebook
    var body: some View {
        if let issue = model.issue {
            HStack {
                Label(issue, systemImage: "exclamationmark.triangle")
                Spacer()
                Button("Retry") { model.retry() }
            }.font(.callout)
        }
    }
}
