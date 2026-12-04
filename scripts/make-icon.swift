import AppKit

// Editable vector artwork, rasterized into every macOS icon size. No external assets.
let output = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)

func drawIcon(size: Int) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(size) / 1024)
    transform.concat()

    func rounded(_ rect: NSRect, radius: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    let background = NSBezierPath(roundedRect: NSRect(x: 62, y: 62, width: 900, height: 900), xRadius: 205, yRadius: 205)
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.67, blue: 0.52, alpha: 1),
               ending: NSColor(srgbRed: 0.07, green: 0.30, blue: 0.26, alpha: 1))!.draw(in: background, angle: -70)
    rounded(NSRect(x: 245, y: 260, width: 425, height: 510), radius: 57,
            color: NSColor(srgbRed: 0.67, green: 0.91, blue: 0.79, alpha: 0.55))
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -13)
    shadow.set()
    rounded(NSRect(x: 330, y: 203, width: 430, height: 530), radius: 57,
            color: NSColor(srgbRed: 0.96, green: 0.98, blue: 0.92, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    rounded(NSRect(x: 440, y: 687, width: 205, height: 88), radius: 32,
            color: NSColor(srgbRed: 0.72, green: 0.94, blue: 0.69, alpha: 1))
    let ink = NSColor(srgbRed: 0.20, green: 0.46, blue: 0.37, alpha: 1)
    rounded(NSRect(x: 408, y: 547, width: 270, height: 32), radius: 16, color: ink)
    rounded(NSRect(x: 408, y: 455, width: 270, height: 32), radius: 16, color: ink.withAlphaComponent(0.65))
    rounded(NSRect(x: 408, y: 363, width: 170, height: 32), radius: 16, color: ink.withAlphaComponent(0.35))
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let image = drawIcon(size: base * scale)
        let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
        try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output).appendingPathComponent(name))
    }
}
