import AppKit
import NoteCore
import SwiftUI

final class StickyPanel: NSPanel {
    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { escape?() }
    var escape: (() -> Void)?
    var advance: (() -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 36,
            event.modifierFlags.intersection([.shift, .control, .command, .option]).isEmpty,
            let text = firstResponder as? NSTextView, !text.hasMarkedText(), advance?() == true
        {
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let panel: StickyPanel
    let model: Notebook
    let id: UUID
    private let preview: Bool
    private var folded: Bool?
    private var changing = false
    private var expandedHeight: CGFloat
    private var heightBeforeDrag: CGFloat?
    private(set) var preferredHeight: CGFloat = 207
    private var tiled = false
    static let foldHeight = NoteGrid.titleHeight

    init(_ note: Note, model: Notebook, occupied: [NSRect], preview: Bool = false) {
        self.model = model
        self.preview = preview
        id = note.id
        panel = StickyPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        expandedHeight = note.placement?.height ?? 207
        preferredHeight = expandedHeight
        super.init()
        panel.isFloatingPanel = false
        panel.title = "Attention"
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        panel.isExcludedFromWindowsMenu = true
        panel.tabbingMode = .disallowed
        let size = CGSize(width: note.placement?.width ?? 352, height: expandedHeight)
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let rows = max(1, Int((visible.height - 25) / (size.height + 16)))
        let cols = max(1, Int((visible.width - 25) / (size.width + 16)))
        let index =
            (0..<(rows * cols)).first { slot in
                let x = visible.maxX - 22 - size.width - CGFloat(slot / rows) * (size.width + 16)
                let top = visible.maxY - 21 - CGFloat(slot % rows) * (size.height + 16)
                let rect = NSRect(x: x, y: top - size.height, width: size.width, height: size.height)
                return !occupied.contains { $0.intersects(rect) }
            } ?? (occupied.count + rows * cols)
        let offset = CGFloat(index / (rows * cols) % 4) * 24
        let x =
            note.placement?.x
            ?? (visible.maxX - 22 - size.width - CGFloat((index / rows) % cols) * (size.width + 16) - offset)
        let top = note.placement?.top ?? (visible.maxY - 21 - CGFloat(index % rows) * (size.height + 16) - offset)
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: false)
        let host = NSHostingView(rootView: StickyView(model: model, id: note.id))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        panel.initialFirstResponder = host
        panel.advance = { [weak model] in model?.advance[note.id]?() ?? false }
        panel.escape = { [weak self] in
            guard let self else { return }
            if self.model.note(self.id)?.isEmpty == true {
                self.model.discardBlank(self.id)
            } else {
                self.panel.resignKey()
            }
        }
        sync(note)
        panel.delegate = self
        remember()
    }

    func sync(_ note: Note, tile: CGRect? = nil) {
        let passive = preview || model.clickThrough
        if panel.ignoresMouseEvents != passive {
            panel.ignoresMouseEvents = passive
            if passive && panel.isKeyWindow {
                // Give up keyboard focus too. The app orders visible notes back without activation.
                panel.makeFirstResponder(nil)
                panel.orderOut(nil)
            }
        }
        panel.hasShadow = !model.clickThrough
        panel.level = note.pinned ? .floating : .normal
        panel.collectionBehavior =
            note.pinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle] : [.moveToActiveSpace, .fullScreenAuxiliary]
        let compact = model.desktop.isFolded(note)
        if folded != compact || tiled != (tile != nil) || (tile != nil && tile != panel.frame) {
            changing = true
            var frame = panel.frame
            if folded == false && !tiled { expandedHeight = frame.height }
            if tiled, tile == nil, let saved = note.placement {
                expandedHeight = saved.height
                frame = CGRect(x: saved.x, y: saved.top - saved.height, width: saved.width, height: saved.height)
            }
            folded = compact
            tiled = tile != nil
            let height = compact ? Self.foldHeight : expandedHeight
            frame = tile ?? CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
            panel.minSize = CGSize(width: NoteGrid.minWidth, height: compact ? Self.foldHeight : NoteGrid.minHeight)
            panel.maxSize = CGSize(width: 1024, height: compact ? Self.foldHeight : 1600)
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
            changing = false
            if !tiled { recover() }
        }
    }

    func keepTileAsPlacement() {
        guard tiled else { return }
        tiled = false
        if folded == true { model.edit(id, content: false) { $0.folded = true } }
        remember()
    }

    func recover(center: Bool = false) {
        var rect = panel.frame
        let screens = NSScreen.screens
        let best = screens.max { a, b in
            let l = a.visibleFrame.intersection(rect)
            let r = b.visibleFrame.intersection(rect)
            return l.width * l.height < r.width * r.height
        }
        guard
            let visible = (center || best?.visibleFrame.intersects(rect) != true ? NSScreen.main : best)?.visibleFrame
        else { return }
        rect.size.width = min(rect.width, visible.width)
        rect.size.height = min(rect.height, visible.height)
        if center {
            rect.origin = CGPoint(x: visible.midX - rect.width / 2, y: visible.midY - rect.height / 2)
        }
        rect.origin.x = max(visible.minX, min(rect.minX, visible.maxX - rect.width))
        rect.origin.y = max(visible.minY, min(rect.minY, visible.maxY - rect.height))
        if panel.frame != rect { panel.setFrame(rect, display: true) }
        remember()
    }

    func fit(_ height: CGFloat? = nil) {
        if let height { preferredHeight = max(196, min(430, ceil(height))) }
        guard !tiled, folded == false, heightBeforeDrag == nil, model.note(id)?.fitHeight != false,
            abs(panel.frame.height - preferredHeight) > 0.5
        else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - preferredHeight
        frame.size.height = preferredHeight
        panel.setFrame(frame, display: true)
        recover()
    }

    func windowWillStartLiveResize(_ notification: Notification) {
        if tiled && !changing { model.desktop.detach() }
        heightBeforeDrag = panel.frame.height
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        if folded == false, let heightBeforeDrag, heightBeforeDrag != panel.frame.height {
            model.edit(id, content: false) { $0.fitHeight = false }
        }
        heightBeforeDrag = nil
        fit()
        remember()
    }

    func windowWillMove(_ notification: Notification) {
        if tiled && !changing { model.desktop.detach() }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        model.desktop.minimized.insert(id)
        model.scheduleChanged()
    }
    func windowDidDeminiaturize(_ notification: Notification) {
        model.desktop.minimized.remove(id)
        if model.hidden || model.desktop.overflow.contains(id) { panel.orderOut(nil) }
        model.scheduleChanged()
    }
    func windowDidMove(_ notification: Notification) { remember() }
    func windowDidResize(_ notification: Notification) { remember() }
    func windowDidResignKey(_ notification: Notification) { model.flush() }

    private func remember() {
        guard !changing, !tiled else { return }
        let frame = panel.frame
        if folded == false { expandedHeight = frame.height }
        let position = Placement(x: frame.minX, top: frame.maxY, width: frame.width, height: expandedHeight)
        model.edit(id, content: false) { $0.placement = position }
    }
}
