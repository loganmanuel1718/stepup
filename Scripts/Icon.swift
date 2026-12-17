import AppKit
let path = URL(fileURLWithPath: CommandLine.arguments[1])
for base in [16, 32, 128, 256, 512] {
    for density in 1...2 {
        let pixels = base * density
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let scale = CGFloat(pixels) / 1024
        context.cgContext.scaleBy(x: scale, y: scale)
        let box = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 181, yRadius: 181)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
        shadow.shadowBlurRadius = 30 * scale
        shadow.shadowOffset = NSSize(width: 0, height: -14 * scale)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.blue.setFill()
        box.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(srgbRed: 0.34, green: 0.51, blue: 1, alpha: 1),
                   ending: NSColor(srgbRed: 0.13, green: 0.14, blue: 0.78, alpha: 1))!.draw(in: box, angle: -70)
        context.cgContext.concatenate(.init(a: 1, b: 0, c: 0.2, d: 1, tx: -95, ty: 0))
        for index in 0...2 {
            let bar = NSBezierPath(roundedRect: NSRect(x: 266 + index * 177, y: 277, width: 131, height: 184 + index * 149), xRadius: 37, yRadius: 37)
            NSColor.white.withAlphaComponent(0.62 + CGFloat(index) * 0.19).setFill()
            bar.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(base)x\(base)" + (density == 1 ? "" : "@2x") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: path.appendingPathComponent(name))
    }
}
