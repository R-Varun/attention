import CoreGraphics
import Foundation

public enum GridCorner: String, Codable, Sendable { case left, right }

public enum NoteSort: String, Codable, CaseIterable, Sendable {
    case recent = "Last edited"
    case oldest = "Oldest first"
    case title = "Title"
    case color = "Color"

    public func ordered(_ notes: [Note], current: String?) -> [Note] {
        notes.sorted { a, b in
            if a.effortKey == current || b.effortKey == current {
                return a.effortKey == current && b.effortKey != current
            }
            switch self {
            case .oldest:
                if a.created != b.created { return a.created < b.created }
            case .title:
                let order = a.displayTitle.localizedStandardCompare(b.displayTitle)
                if order != .orderedSame { return order == .orderedAscending }
            case .color:
                if a.tint != b.tint { return a.tint.rawValue < b.tint.rawValue }
            case .recent: break
            }
            if a.touched != b.touched { return a.touched > b.touched }
            return a.id.uuidString < b.id.uuidString
        }
    }
}

/// All coordinates use AppKit's bottom-left origin and the display's visible frame.
public enum NoteGrid {
    public static let titleHeight: CGFloat = 47
    public static let minWidth: CGFloat = 312
    public static let minHeight: CGFloat = 192
    public static let gap: CGFloat = 12
    public static let inset: CGFloat = 18

    public struct Item: Sendable {
        public let id: UUID
        public let folded: Bool
        public let height: CGFloat
        public init(_ id: UUID, folded: Bool, height: CGFloat) {
            self.id = id
            self.folded = folded
            self.height = height
        }
    }

    public struct Plan: Sendable {
        public var frames: [UUID: CGRect] = [:]
        public var compact: Set<UUID> = []
        public var overflow: Set<UUID> = []
        public init() {}
    }

    public static func plan(_ items: [Item], in screen: CGRect, corner: GridCorner) -> Plan {
        let area = screen.insetBy(
            dx: min(inset, max(0, (screen.width - minWidth) / 2)),
            dy: min(inset, max(0, (screen.height - minHeight) / 2))
        ).integral
        guard area.width >= minWidth, area.height >= titleHeight else {
            var result = Plan()
            result.overflow = Set(items.map(\.id))
            return result
        }
        // Prefer the ordinary sticky width. Use narrower columns only when necessary.
        let normal = min(352, area.width)
        let columns = max(1, Int((area.width + gap) / (minWidth + gap)))
        let narrow = min(normal, floor((area.width - gap * CGFloat(columns - 1)) / CGFloat(columns)))
        func pack(width: CGFloat, cap: CGFloat, expanded: Int) -> Plan {
            var result = Plan()
            var top = area.maxY
            var offset: CGFloat = 0
            var count = 0
            for item in items {
                let fold = item.folded || count >= expanded || area.height < minHeight
                let height = fold ? titleHeight : min(area.height, cap, max(minHeight, ceil(item.height)))
                if top - height < area.minY {
                    offset += width + gap
                    top = area.maxY
                }
                guard offset + width <= area.width else {
                    result.overflow.insert(item.id)
                    continue
                }
                let x = corner == .left ? area.minX + offset : area.maxX - offset - width
                result.frames[item.id] = CGRect(x: x, y: top - height, width: width, height: height)
                if fold && !item.folded { result.compact.insert(item.id) }
                if !fold { count += 1 }
                top -= height + gap
            }
            return result
        }
        let natural = pack(width: normal, cap: 430, expanded: items.count)
        if natural.overflow.isEmpty { return natural }
        for cap: CGFloat in [430, 260, minHeight] {
            let result = pack(width: narrow, cap: cap, expanded: items.count)
            if result.overflow.isEmpty { return result }
        }
        // Reserve readable title rows for the tail before shrinking a window below
        // its editor's minimum. Only an entire screen of titles can overflow.
        var low = 0
        var high = items.count
        var best = pack(width: narrow, cap: minHeight, expanded: 0)
        if !best.overflow.isEmpty {
            // A requested note must still be editable on a full screen.
            return items.first?.folded == false ? pack(width: narrow, cap: minHeight, expanded: 1) : best
        }
        while low < high {
            let mid = (low + high + 1) / 2
            let next = pack(width: narrow, cap: minHeight, expanded: mid)
            if next.overflow.isEmpty {
                low = mid
                best = next
            } else {
                high = mid - 1
            }
        }
        if low == 0 && items.first?.folded == false && area.height >= minHeight {
            return pack(width: narrow, cap: minHeight, expanded: 1)
        }
        return best
    }
}
