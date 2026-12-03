// Draws the app icon: a rounded "R" monogram with a sparkle on a violet-to-magenta tile.
// Usage: swift icon.swift <out.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px), inset = s * 0.1, tile = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)

    // Tile: deep violet bottom-left to hot magenta top-right, plus a soft gloss on the upper half.
    NSGradient(colors: [NSColor(red: 0.27, green: 0.10, blue: 0.55, alpha: 1),
                        NSColor(red: 0.62, green: 0.16, blue: 0.75, alpha: 1),
                        NSColor(red: 0.95, green: 0.33, blue: 0.67, alpha: 1)])!
        .draw(in: shape, angle: 45)
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(starting: NSColor(white: 1, alpha: 0.22), ending: NSColor(white: 1, alpha: 0))!
        .draw(in: NSRect(x: tile.minX, y: tile.midY, width: tile.width, height: tile.height / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    NSColor(white: 1, alpha: 0.25).setStroke()
    shape.lineWidth = max(1, s * 0.006)
    shape.stroke()

    // Monogram with a gentle drop shadow.
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(red: 0.15, green: 0.02, blue: 0.3, alpha: 0.45)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.015)
    shadow.shadowBlurRadius = s * 0.03
    let font = NSFont.systemFont(ofSize: s * 0.56, weight: .heavy)
    let rounded = font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: s * 0.56) } ?? font
    let r = NSAttributedString(string: "R", attributes: [.font: rounded, .foregroundColor: NSColor.white, .shadow: shadow])
    let size = r.size()
    r.draw(at: NSPoint(x: (s - size.width) / 2 - s * 0.03, y: (s - size.height) / 2 - s * 0.01))

    // Sparkle at the top right of the letter.
    let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.17, weight: .bold).applying(.init(paletteColors: [.white]))
    if let star = NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        star.draw(in: NSRect(x: s * 0.66, y: s * 0.62, width: star.size.width, height: star.size.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try png(base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
