import CoreGraphics
import Foundation
import NoteCore
import Testing

struct NoteGridTests {
    @Test func cornersMirrorAndFillDownBeforeWrapping() throws {
        let screen = CGRect(x: -1440, y: 38, width: 1440, height: 800)
        let items = (0..<5).map { _ in NoteGrid.Item(UUID(), folded: false, height: 230) }
        let left = NoteGrid.plan(items, in: screen, corner: .left)
        let right = NoteGrid.plan(items, in: screen, corner: .right)
        let first = try #require(left.frames[items[0].id])
        #expect(first.minX == screen.minX + NoteGrid.inset)
        #expect(first.maxY == screen.maxY - NoteGrid.inset)
        #expect(left.frames[items[1].id]?.maxY == first.minY - NoteGrid.gap)
        #expect(left.frames[items[3].id]?.minX == first.maxX + NoteGrid.gap)
        for item in items {
            let a = try #require(left.frames[item.id])
            let b = try #require(right.frames[item.id])
            #expect(a.minY == b.minY && a.size == b.size)
            #expect(screen.maxX - b.maxX == a.minX - screen.minX)
        }
    }

    @Test func wrappingKeepsEveryNoteAccountedFor() throws {
        for size in [
            CGSize(width: 1920, height: 980), CGSize(width: 1024, height: 689),
            CGSize(width: 720, height: 433), CGSize(width: 325, height: 360),
        ] {
            let screen = CGRect(origin: CGPoint(x: -210, y: -560), size: size)
            for n in [1, 3, 6, 16, 48, 105] {
                let items = (0..<n).map { index -> NoteGrid.Item in
                    let height = 180 + (index * 71) % 350
                    let folded = index % 4 == 2
                    return NoteGrid.Item(UUID(), folded: folded, height: CGFloat(height))
                }
                let plan = NoteGrid.plan(items, in: screen, corner: .right)
                let frames = Array(plan.frames.values)
                #expect(frames.count + plan.overflow.count == items.count)
                #expect(Set(plan.frames.keys).isDisjoint(with: plan.overflow))
                #expect(try #require(plan.frames[items[0].id]).height >= NoteGrid.minHeight)
                for (index, rect) in frames.enumerated() {
                    #expect(screen.contains(rect))
                    #expect(rect.width >= NoteGrid.minWidth)
                    #expect(rect.height == NoteGrid.titleHeight || rect.height >= NoteGrid.minHeight)
                    #expect(!frames.dropFirst(index + 1).contains { rect.intersects($0) })
                }
            }
        }
    }

    @Test func extraSpaceRestoresEditorsAndKeepsManualFolds() throws {
        let items = (0..<6).map { NoteGrid.Item(UUID(), folded: $0 == 1, height: 270) }
        let small = NoteGrid.plan(items, in: CGRect(x: 0, y: 0, width: 600, height: 650), corner: .left)
        #expect(!small.compact.isEmpty && small.overflow.isEmpty)
        #expect(!small.compact.contains(items[1].id))
        let large = NoteGrid.plan(items, in: CGRect(x: 0, y: 0, width: 1700, height: 998), corner: .left)
        #expect(large.compact.isEmpty && large.overflow.isEmpty)
        #expect(large.frames[items[1].id]?.height == NoteGrid.titleHeight)
        #expect(large.frames[items[2].id]?.height == 270)
    }

    @Test func currentAlwaysWinsAndSortUsesNaturalOrder() {
        var first = Note(now: Date(timeIntervalSince1970: 10))
        first.tint = .sage
        first.title = "Fix 10"
        var next = Note(now: Date(timeIntervalSince1970: 20))
        next.title = "Fix 2"
        let notes = [next, first]
        #expect(NoteSort.title.ordered(notes, current: nil).first == next)
        #expect(NoteSort.recent.ordered(notes, current: nil).first == next)
        #expect(NoteSort.oldest.ordered(notes, current: nil).first == first)
        #expect(NoteSort.color.ordered(notes, current: nil).first == next)
        for sort in NoteSort.allCases {
            #expect(sort.ordered(notes, current: first.effortKey).first == first)
        }
    }
}
