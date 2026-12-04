// Draws the app icon: a sun setting into water on a night-blue tile, cut by waves that
// widen towards the bottom. The menu bar glyph (MenuBarIcon.swift) is the same sun. To redraw packaging/AppIcon.icns:
//   swift scripts/make-icon.swift /tmp/AppIcon.iconset
//   iconutil -c icns /tmp/AppIcon.iconset -o packaging/AppIcon.icns
// A path ending in .png writes a single 1024 px image instead.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ colors: [UInt32], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
               colors: colors.map { color($0) } as CFArray, locations: locations)!
}

/// A sine wave across `x0...x1`, one period long.
func wave(y: CGFloat, amplitude: CGFloat, from x0: CGFloat, to x1: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for step in 0...120 {
        let t = CGFloat(step) / 120
        let point = CGPoint(x: x0 + (x1 - x0) * t, y: y + amplitude * sin((t + 0.1) * 2 * .pi))
        step == 0 ? path.move(to: point) : path.addLine(to: point)
    }
    return path
}

func drawIcon(in context: CGContext) {
    // The macOS icon grid: an 824 pt rounded tile centred on the 1024 canvas.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // The tile, with the soft shadow macOS icons sit on.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: color(0x000000, 0.35))
    context.addPath(shape)
    context.setFillColor(color(0x120F33))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()

    // Night sky, with a warm glow around the sun.
    context.drawLinearGradient(gradient([0x2D2670, 0x120F33], [0, 1]),
                               start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [color(0xFF7A85, 0.38), color(0xFF7A85, 0)] as CFArray, locations: [0, 1])!
    context.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 480), startRadius: 0,
                               endCenter: CGPoint(x: 512, y: 480), endRadius: 430, options: [])

    // The sun, setting into water: gaps that widen towards the bottom are cut out of it.
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    let disc = CGRect(x: 262, y: 270, width: 500, height: 500)
    context.saveGState()
    context.addEllipse(in: disc)
    context.clip()
    context.drawLinearGradient(gradient([0xFFE6A8, 0xFF9A6B, 0xF0507E], [0, 0.5, 1]),
                               start: CGPoint(x: 0, y: disc.maxY), end: CGPoint(x: 0, y: disc.minY), options: [])
    context.restoreGState()
    context.setBlendMode(.clear)
    context.setLineCap(.round)
    for (y, width) in [(470.0, 18.0), (395.0, 26.0), (325.0, 34.0)] {
        context.addPath(wave(y: y, amplitude: 12, from: 200, to: 824))
        context.setLineWidth(width)
        context.strokePath()
    }
    context.endTransparencyLayer()

    // A faint sheen over the top of the tile, and a thin rim along its edge.
    let sheen = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [color(0xFFFFFF, 0.08), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(sheen, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.midY), options: [])
    context.resetClip()
    context.addPath(CGPath(roundedRect: tile.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    context.setStrokeColor(color(0xFFFFFF, 0.12))
    context.setLineWidth(4)
    context.strokePath()
    context.restoreGState()
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.imageInterpolation = .high
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon(in: cg)
    context.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset")
if output.pathExtension == "png" {
    try! png(pixels: 1024).write(to: output)
} else {
    try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for points in [16, 32, 128, 256, 512] {
        try! png(pixels: points).write(to: output.appending(path: "icon_\(points)x\(points).png"))
        try! png(pixels: points * 2).write(to: output.appending(path: "icon_\(points)x\(points)@2x.png"))
    }
}
