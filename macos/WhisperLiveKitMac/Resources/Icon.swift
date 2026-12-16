import AppKit

// Render every Finder size from the same vector paths.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840),
                                xRadius: 190, yRadius: 190)
        NSGradient(starting: NSColor(srgbRed: 0.08, green: 0.08, blue: 0.24, alpha: 1),
                   ending: NSColor(srgbRed: 0.26, green: 0.2, blue: 0.63, alpha: 1))!.draw(in: tile, angle: 70)
        NSColor(srgbRed: 0.40, green: 0.96, blue: 0.88, alpha: 1).setFill()
        for (index, length) in [94, 210, 360, 158, 268, 194, 92].enumerated() {
            let bar = NSRect(x: 246 + CGFloat(index * 80), y: 605 - CGFloat(length) / 2,
                             width: 52, height: CGFloat(length))
            NSBezierPath(roundedRect: bar, xRadius: 26, yRadius: 26).fill()
        }
        NSColor.white.setFill()
        for rect in [NSRect(x: 219, y: 298, width: 219, height: 58),
                     NSRect(x: 468, y: 298, width: 337, height: 58)] {
            NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
