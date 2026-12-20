import AppKit

@MainActor enum Brand {
    static let standardMark = menuBarMark(clickThrough: false)
    static let passiveMark = menuBarMark(clickThrough: true)

    /// Keep the paper silhouette and its hit area fixed as the mode changes.
    private static func menuBarMark(clickThrough: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 19), flipped: true) { _ in
            let sheet = NSBezierPath()
            sheet.move(to: NSPoint(x: 5, y: 1))
            sheet.line(to: NSPoint(x: 14, y: 1))
            sheet.curve(
                to: NSPoint(x: 18, y: 5), controlPoint1: NSPoint(x: 17, y: 1), controlPoint2: NSPoint(x: 18, y: 2))
            sheet.line(to: NSPoint(x: 18, y: 12.5))
            sheet.line(to: NSPoint(x: 12.5, y: 18))
            sheet.line(to: NSPoint(x: 5, y: 18))
            sheet.curve(
                to: NSPoint(x: 1, y: 14), controlPoint1: NSPoint(x: 2, y: 18), controlPoint2: NSPoint(x: 1, y: 17))
            sheet.line(to: NSPoint(x: 1, y: 5))
            sheet.curve(
                to: NSPoint(x: 5, y: 1), controlPoint1: NSPoint(x: 1, y: 2), controlPoint2: NSPoint(x: 2, y: 1))
            sheet.close()
            NSColor.black.setFill()
            sheet.fill()
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setBlendMode(.clear)
            if clickThrough {
                context.addLines(between: [
                    CGPoint(x: 5, y: 3.5), CGPoint(x: 15, y: 9.5), CGPoint(x: 10.7, y: 10),
                    CGPoint(x: 13, y: 14), CGPoint(x: 11, y: 15.1), CGPoint(x: 8.7, y: 11),
                    CGPoint(x: 6, y: 14.2),
                ])
                context.fillPath()
                return true
            }
            context.setLineWidth(2.45)
            context.setLineCap(.round)
            context.strokeEllipse(in: CGRect(x: 5.5, y: 5.3, width: 7, height: 7))
            context.move(to: CGPoint(x: 12.5, y: 5.5))
            context.addLine(to: CGPoint(x: 12.5, y: 12.3))
            context.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = clickThrough ? "Attention, click through notes enabled" : "Attention"
        return image
    }
}
