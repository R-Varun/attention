import AppKit
import NoteCore

enum GroupCommand: Equatable {
    case tile(GridCorner)
    case sort(NoteSort)
    case keepTopClear, fold, expand, focus, restore, minimize, unminimize

    var title: String {
        switch self {
        case .tile(.left): "Top left"
        case .tile(.right): "Top right"
        case .keepTopClear: "Keep top clear"
        case .sort(let order): order.rawValue
        case .fold: "Fold all to titles"
        case .expand: "Expand all"
        case .focus: "Fold other notes"
        case .restore: "Restore original layout"
        case .minimize: "Minimize all notes"
        case .unminimize: "Restore minimized notes"
        }
    }

    var symbol: String {
        switch self {
        case .tile(.left): "rectangle.inset.topleft.filled"
        case .tile(.right): "rectangle.inset.topright.filled"
        case .keepTopClear: "menubar.rectangle"
        case .sort: "arrow.up.arrow.down"
        case .fold: "chevron.up.2"
        case .expand: "chevron.down.2"
        case .focus: "rectangle.topthird.inset.filled"
        case .restore: "arrow.uturn.backward"
        case .minimize: "arrow.down.to.line"
        case .unminimize: "rectangle.on.rectangle"
        }
    }
}

/// Only view preferences go in defaults. The original free positions remain in the
/// book while the grid is active. No copies of text, history or timers.
struct DesktopSettings: Equatable, Codable {
    var corner: GridCorner?
    var keepTopClear: Bool?
    var order: NoteSort = .recent
    var display: UInt32?
    var originalFolds: [UUID: Bool] = [:]
    var orderedIDs: [UUID] = []
}

@MainActor @Observable final class NoteDesktop {
    private(set) var settings = DesktopSettings() {
        didSet {
            guard oldValue != settings, let defaults else { return }
            defaults.set(try? JSONEncoder().encode(settings), forKey: "noteArrangement")
        }
    }
    private(set) var compact: Set<UUID> = []
    private(set) var overflow: Set<UUID> = []
    var minimized: Set<UUID> = []
    @ObservationIgnored private var defaults: UserDefaults?
    @ObservationIgnored private var lastCurrent: String?
    @ObservationIgnored var perform: (GroupCommand, UUID?) -> Void = { _, _ in }
    @ObservationIgnored var detach: () -> Void = {}

    func load(_ defaults: UserDefaults) {
        if let data = defaults.data(forKey: "noteArrangement"),
            let saved = try? JSONDecoder().decode(DesktopSettings.self, from: data)
        {
            settings = saved
        }
        self.defaults = defaults
    }

    var tiled: Bool { settings.corner != nil }
    func isFolded(_ note: Note) -> Bool { note.folded || compact.contains(note.id) }

    func apply(_ command: GroupCommand, model: Notebook, display: UInt32?, source: UUID?) {
        let notes = model.openNotes
        guard !notes.isEmpty, !model.locked else { return }
        var next = settings
        if command == .restore {
            for note in notes {
                if let original = next.originalFolds[note.id] {
                    model.edit(note.id, content: false) { $0.folded = original }
                }
            }
            reset()
            return
        }
        let current = model.book.currentEffortID
        let keep = source ?? notes.first(where: { $0.effortKey == current })?.id
        switch command {
        case .keepTopClear:
            next.keepTopClear = next.keepTopClear != true
            // Changing the margin should not re-sort notes after edits or move displays.
            if tiled {
                settings = next
                return
            }
        case .tile(let corner): next.corner = corner
        case .sort(let order): next.order = order
        case .focus: guard let keep, notes.contains(where: { $0.id == keep }) else { return }
        case .expand, .fold: break
        default: return
        }
        if !tiled || command == .tile(.left) || command == .tile(.right) { next.display = display }
        next.corner = next.corner ?? .right
        for note in notes {
            if next.originalFolds[note.id] == nil { next.originalFolds[note.id] = note.folded }
            switch command {
            case .fold, .expand, .focus:
                model.edit(note.id, content: false) {
                    $0.folded = command == .fold || (command == .focus && note.id != keep)
                }
            default: break
            }
        }
        next.orderedIDs = next.order.ordered(notes, current: current).map(\.id)
        lastCurrent = current
        settings = next
        if command == .focus, let keep { prioritize(keep) }
    }

    func prioritize(_ id: UUID) {
        guard tiled else { return }
        var order = settings.orderedIDs.filter { $0 != id }
        order.insert(id, at: 0)
        settings.orderedIDs = order
    }

    func reset() {
        var free = DesktopSettings()
        free.order = settings.order
        settings = free
        compact = []
        overflow = []
    }

    func plan(notes: [Note], current: String?, in screen: CGRect, height: (Note) -> CGFloat) -> NoteGrid.Plan {
        guard let corner = settings.corner else { return .init() }
        let byID = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0) })
        var next = settings
        // Editing a title or a step must not move the window under the cursor.
        // Re-sort on a command or membership change, and promote newly selected work.
        if Set(next.orderedIDs) != Set(byID.keys) || next.orderedIDs.count != byID.count {
            next.orderedIDs = next.order.ordered(notes, current: current).map(\.id)
            next.originalFolds = next.originalFolds.filter { byID[$0.key] != nil }
        }
        for note in notes where next.originalFolds[note.id] == nil { next.originalFolds[note.id] = note.folded }
        if current != lastCurrent, let id = notes.first(where: { $0.effortKey == current })?.id {
            next.orderedIDs.removeAll { $0 == id }
            next.orderedIDs.insert(id, at: 0)
        }
        lastCurrent = current
        if next != settings { settings = next }
        let items = next.orderedIDs.compactMap { byID[$0] }.map {
            NoteGrid.Item($0.id, folded: $0.folded, height: height($0))
        }
        var available = screen
        if next.keepTopClear == true {
            // Reserve space for browser chrome and the page header above every column.
            let spare = max(0, screen.height - NoteGrid.minHeight - 2 * NoteGrid.inset)
            available.size.height -= min(160, spare)
        }
        let result = NoteGrid.plan(items, in: available, corner: corner)
        if compact != result.compact { compact = result.compact }
        if overflow != result.overflow { overflow = result.overflow }
        return result
    }
}

extension NSScreen {
    var attentionID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    static var underPointer: NSScreen? { screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? main }
}
