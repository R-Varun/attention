import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let source = URL(fileURLWithPath: "Artwork/Attention.icon/Assets/Attention.png")
guard let provider = CGDataProvider(url: source as CFURL),
    let master = CGImage(
        pngDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
    let sheet = master.cropping(to: CGRect(x: 90, y: 103, width: 1049, height: 1066))
else { fatalError("Missing Attention icon master") }
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        let canvas = CGRect(x: 0, y: 0, width: size, height: size)
        let pad = points <= 32 ? CGFloat(points / 16 * scale) : CGFloat(size) * 0.08984375
        let bounds = canvas.insetBy(dx: pad, dy: pad)
        let corner = bounds.width * 0.25
        context.clear(canvas)
        context.interpolationQuality = .high
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.clip()
        context.draw(sheet, in: bounds)
        let filename = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appending(path: filename))
    }
}
