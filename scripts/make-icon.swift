// Draws the app icon: a dusk landscape filling the tile, its sun leaving motion echoes
// to say "this wallpaper moves". To redraw packaging/AppIcon.icns:
//   swift scripts/make-icon.swift /tmp/icon.png, then make an .iconset of 16-1024 px with
//   `sips -z` and run `iconutil -c icns <folder>.iconset -o packaging/AppIcon.icns`.
import AppKit

let size = 1024.0
let output = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let context = NSGraphicsContext.current!.cgContext
    func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    // The macOS icon grid: an 824 pt rounded tile centred on the 1024 canvas, with a soft shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.35))
    context.addPath(shape)
    context.setFillColor(color(0x10183A))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()

    // Sky: night at the top, warm at the horizon.
    let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                         colors: [color(0x10183A), color(0x4A2F7A), color(0xD9607A), color(0xFFB067)] as CFArray,
                         locations: [0, 0.42, 0.74, 1])!
    context.drawLinearGradient(sky, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: 380), options: [.drawsAfterEndLocation])

    // The sun and the echoes it leaves as it moves right.
    let sun = CGPoint(x: 625, y: 545)
    for (index, alpha) in [0.10, 0.18, 0.30].enumerated() {
        let x = sun.x - CGFloat(3 - index) * 70
        context.setFillColor(color(0xFFE3A3, alpha))
        context.fillEllipse(in: CGRect(x: x - 92, y: sun.y - 92, width: 184, height: 184))
    }
    context.setFillColor(color(0xFFF1C9))
    context.fillEllipse(in: CGRect(x: sun.x - 92, y: sun.y - 92, width: 184, height: 184))

    // Three ranges of hills, lighter with distance.
    func hills(_ base: CGFloat, _ peaks: [(x: CGFloat, y: CGFloat)], _ fill: CGColor) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: tile.minX, y: tile.minY))
        path.addLine(to: CGPoint(x: tile.minX, y: base))
        var last = CGPoint(x: tile.minX, y: base)
        for peak in peaks {
            let point = CGPoint(x: peak.x, y: peak.y)
            path.addCurve(to: point, control1: CGPoint(x: (last.x + point.x) / 2, y: last.y),
                          control2: CGPoint(x: (last.x + point.x) / 2, y: point.y))
            last = point
        }
        path.addLine(to: CGPoint(x: tile.maxX, y: tile.minY))
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(fill)
        context.fillPath()
    }
    hills(455, [(270, 500), (480, 440), (720, 480), (924, 430)], color(0x8E4C7E))
    hills(350, [(240, 340), (470, 395), (700, 330), (924, 375)], color(0x4E2E66))
    hills(250, [(320, 290), (580, 225), (810, 270), (924, 245)], color(0x1C1838))

    // A thin highlight along the top edge, like glass over a screen.
    context.resetClip()
    context.addPath(CGPath(roundedRect: tile.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    context.setStrokeColor(color(0xFFFFFF, 0.14))
    context.setLineWidth(4)
    context.strokePath()
    context.restoreGState()
    return true
}

let rep = NSBitmapImageRep(cgImage: image.cgImage(forProposedRect: nil, context: nil, hints: nil)!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
