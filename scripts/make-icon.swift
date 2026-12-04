// Draws the app icon: a glassy play button with a dusk landscape inside it, on a night-blue
// tile: a video that is a wallpaper. To redraw packaging/AppIcon.icns:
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

/// A play triangle pointing right with rounded corners, its centroid at `center`.
func playTriangle(center: CGPoint, height: CGFloat, radius: CGFloat) -> CGPath {
    let width = height * sqrt(3) / 2
    let left = center.x - width / 3
    let corners = [CGPoint(x: left, y: center.y + height / 2),
                   CGPoint(x: left + width, y: center.y),
                   CGPoint(x: left, y: center.y - height / 2)]
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left, y: center.y))
    for index in 0..<3 {
        path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % 3], radius: radius)
    }
    path.closeSubpath()
    return path
}

func drawIcon(in context: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    // The macOS icon grid: an 824 pt rounded tile centred on the 1024 canvas.
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // The tile, with the soft shadow macOS icons sit on.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: color(0x000000, 0.4))
    context.addPath(shape)
    context.setFillColor(color(0x0B1030))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()

    // Night blue, lighter towards the top, with a violet glow where the button sits.
    context.drawLinearGradient(gradient([0x2A2F6E, 0x141943, 0x090C24], [0, 0.55, 1]),
                               start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
    context.drawRadialGradient(
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [color(0x8B5CF6, 0.55), color(0x8B5CF6, 0)] as CFArray, locations: [0, 1])!,
        startCenter: CGPoint(x: 540, y: 520), startRadius: 0,
        endCenter: CGPoint(x: 540, y: 520), endRadius: 420, options: [])

    let center = CGPoint(x: 532, y: 512)
    let height: CGFloat = 580
    let radius: CGFloat = 64

    let button = playTriangle(center: center, height: height, radius: radius)

    // A warm glow under the button.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: color(0xFF7A59, 0.55))
    context.addPath(button)
    context.setFillColor(color(0xFFB067))
    context.fillPath()
    context.restoreGState()

    // The scene inside the button.
    context.saveGState()
    context.addPath(button)
    context.clip()
    let top = center.y + height / 2, bottom = center.y - height / 2
    context.drawLinearGradient(gradient([0x3B2A86, 0x9B4A9A, 0xF0707A, 0xFFC27A], [0, 0.4, 0.72, 1]),
                               start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: center.y - 40), options: [.drawsAfterEndLocation])

    // The sun, with a halo.
    let sun = CGPoint(x: 540, y: 552)
    context.drawRadialGradient(
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [color(0xFFF1C9, 0.7), color(0xFFF1C9, 0)] as CFArray, locations: [0, 1])!,
        startCenter: sun, startRadius: 60, endCenter: sun, endRadius: 170, options: [])
    context.setFillColor(color(0xFFF4D6))
    context.fillEllipse(in: CGRect(x: sun.x - 58, y: sun.y - 58, width: 116, height: 116))

    // Three ranges of hills, darker as they come closer.
    func hills(_ points: [CGPoint], _ fill: CGColor) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 300, y: bottom - 10))
        path.addLine(to: CGPoint(x: 300, y: points[0].y))
        var last = CGPoint(x: 300, y: points[0].y)
        for point in points {
            path.addCurve(to: point, control1: CGPoint(x: (last.x + point.x) / 2, y: last.y),
                          control2: CGPoint(x: (last.x + point.x) / 2, y: point.y))
            last = point
        }
        path.addLine(to: CGPoint(x: last.x, y: bottom - 10))
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(fill)
        context.fillPath()
    }
    hills([CGPoint(x: 300, y: 500), CGPoint(x: 430, y: 525), CGPoint(x: 600, y: 470), CGPoint(x: 890, y: 505)], color(0xB0568A))
    hills([CGPoint(x: 300, y: 420), CGPoint(x: 470, y: 455), CGPoint(x: 640, y: 405), CGPoint(x: 890, y: 440)], color(0x5E2F78))
    hills([CGPoint(x: 300, y: 350), CGPoint(x: 420, y: 330), CGPoint(x: 590, y: 372), CGPoint(x: 890, y: 320)], color(0x221A4A))

    // Glass: a sheen over the top half.
    context.drawLinearGradient(
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!,
        start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: center.y + 20), options: [])
    context.restoreGState()

    // A thin bright rim around the button.
    context.addPath(button)
    context.setStrokeColor(color(0xFFFFFF, 0.35))
    context.setLineWidth(5)
    context.strokePath()

    // And a faint one along the tile's edge.
    context.resetClip()
    let inset = tile.insetBy(dx: 2, dy: 2)
    context.addPath(CGPath(roundedRect: inset, cornerWidth: 183, cornerHeight: 183, transform: nil))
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
