import AppKit
import CoreGraphics
import WallpaperCore

/// Draws the weather in two halves, so creatures and toys are among it: what falls far away goes
/// behind them, and what is near or lies on the ledges in front.
extension CompanionCanvasView {
    private static let snowShades = [0.55, 0.78, 0.95].map { NSColor(red: 0.95, green: 0.97, blue: 1, alpha: $0).cgColor }
    private static let rainShades = [0.20, 0.32, 0.46].map { NSColor(red: 0.80, green: 0.89, blue: 1, alpha: $0).cgColor }
    private static let leafColors: [(NSColor, NSColor)] = [
        (NSColor(red: 0.86, green: 0.36, blue: 0.13, alpha: 1), NSColor(red: 0.58, green: 0.20, blue: 0.08, alpha: 1)),
        (NSColor(red: 0.95, green: 0.62, blue: 0.16, alpha: 1), NSColor(red: 0.70, green: 0.38, blue: 0.08, alpha: 1)),
        (NSColor(red: 0.76, green: 0.20, blue: 0.17, alpha: 1), NSColor(red: 0.48, green: 0.10, blue: 0.12, alpha: 1)),
        (NSColor(red: 0.90, green: 0.76, blue: 0.27, alpha: 1), NSColor(red: 0.64, green: 0.50, blue: 0.13, alpha: 1)),
        (NSColor(red: 0.66, green: 0.42, blue: 0.20, alpha: 1), NSColor(red: 0.42, green: 0.25, blue: 0.11, alpha: 1)),
    ]

    /// This view's part of the desk, with room for what sticks out.
    private var shown: CGRect { CGRect(origin: origin, size: bounds.size).insetBy(dx: -40, dy: -40) }

    func drawFalling(_ sky: WeatherSky, near: Bool, in ctx: CGContext) {
        guard !sky.drops.isEmpty else { return }
        let shown = shown
        // One path for each shade: hundreds of pieces cost a few fills
        let soft = CGMutablePath()
        let snow = (0..<3).map { _ in CGMutablePath() }, rain = (0..<3).map { _ in CGMutablePath() }
        for drop in sky.drops where (drop.depth > 0.6) == near && shown.contains(drop.position) {
            let shade = min(2, Int(drop.depth * 3))
            switch drop.kind {
            case .snow:
                if drop.size > 1.8 {
                    let blur = drop.size * 1.7
                    soft.addEllipse(in: CGRect(x: drop.position.x - blur, y: drop.position.y - blur, width: blur * 2, height: blur * 2))
                }
                snow[shade].addEllipse(in: CGRect(x: drop.position.x - drop.size, y: drop.position.y - drop.size,
                                                  width: drop.size * 2, height: drop.size * 2))
            case .rain:
                let length = 0.012 + drop.depth * 0.012
                rain[shade].move(to: drop.position)
                rain[shade].addLine(to: CGPoint(x: drop.position.x - drop.velocity.x * length,
                                                y: drop.position.y - drop.velocity.y * length))
            case .leaves:
                drawLeaf(at: drop.position, size: drop.size, angle: drop.angle, look: drop.look,
                         face: cos(drop.angle * 0.8 + Double(drop.look)), opacity: 1, in: ctx)
            }
        }
        // Near flakes are out of focus: a pale rim around each
        if !soft.isEmpty {
            ctx.setFillColor(NSColor(red: 0.90, green: 0.94, blue: 1, alpha: 0.22).cgColor)
            ctx.addPath(soft)
            ctx.fillPath()
        }
        for shade in 0..<3 {
            if !snow[shade].isEmpty {
                ctx.setFillColor(Self.snowShades[shade])
                ctx.addPath(snow[shade])
                ctx.fillPath()
            }
            if !rain[shade].isEmpty {
                ctx.setStrokeColor(Self.rainShades[shade])
                ctx.setLineWidth(0.8 + Double(shade) * 0.35)
                ctx.setLineCap(.round)
                ctx.addPath(rain[shade])
                ctx.strokePath()
            }
        }
    }

    func drawLying(_ sky: WeatherSky, in ctx: CGContext) {
        let shown = shown
        for drift in sky.drifts where drift.deepest > 0.4 { drawDrift(drift, shown: shown, in: ctx) }
        for leaf in sky.leaves where shown.contains(leaf.position) {
            drawLeaf(at: CGPoint(x: leaf.position.x, y: leaf.position.y - 2), size: leaf.size, angle: leaf.angle,
                     look: leaf.look, face: 0.42, opacity: leaf.opacity, in: ctx)
        }
        if !sky.splashes.isEmpty {
            let path = CGMutablePath()
            for splash in sky.splashes where shown.contains(splash.position) {
                let radius = 0.6 + splash.opacity
                path.addEllipse(in: CGRect(x: splash.position.x - radius, y: splash.position.y - radius,
                                           width: radius * 2, height: radius * 2))
            }
            ctx.setFillColor(NSColor(red: 0.84, green: 0.92, blue: 1, alpha: 0.6).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    /// A soft bank along the ledge. On the floor, where there may be nothing under it but the
    /// video, it fades out downward instead of ending in a line.
    private func drawDrift(_ drift: WeatherSky.Drift, shown: CGRect, in ctx: CGContext) {
        let ledge = drift.ledge, cell = WeatherSky.Drift.cell
        guard ledge.maxX > shown.minX, ledge.minX < shown.maxX, shown.minY < ledge.y, ledge.y < shown.maxY else { return }
        let first = max(0, Int((shown.minX - ledge.minX) / cell)), last = min(drift.heights.count, Int((shown.maxX - ledge.minX) / cell) + 1)
        guard first < last else { return }
        let base = drift.isFloor ? min(26, drift.deepest * 1.6) : 0.5
        func point(_ i: Int) -> CGPoint {
            CGPoint(x: ledge.minX + (Double(i) + 0.5) * cell, y: ledge.y - drift.heights[i])
        }
        let path = CGMutablePath()
        let left = CGPoint(x: point(first).x - cell / 2, y: ledge.y + base), right = CGPoint(x: point(last - 1).x + cell / 2, y: ledge.y + base)
        path.move(to: left)
        path.addLine(to: CGPoint(x: left.x, y: drift.isFloor ? point(first).y : ledge.y))
        for i in first..<last - 1 {
            let here = point(i), next = point(i + 1)
            path.addQuadCurve(to: CGPoint(x: (here.x + next.x) / 2, y: (here.y + next.y) / 2), control: here)
        }
        path.addLine(to: CGPoint(x: right.x, y: drift.isFloor ? point(last - 1).y : ledge.y))
        path.addLine(to: right)
        path.closeSubpath()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let top = ledge.y - drift.deepest
        let colors = [NSColor(red: 0.98, green: 0.99, blue: 1, alpha: 0.97).cgColor,
                      NSColor(red: 0.84, green: 0.90, blue: 0.98, alpha: 0.95).cgColor,
                      NSColor(red: 0.80, green: 0.87, blue: 0.97, alpha: drift.isFloor ? 0 : 0.9).cgColor]
        let middle = drift.deepest / (drift.deepest + base)
        if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                  locations: [0, min(0.95, middle), 1]) {
            ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: ledge.y + base), options: [])
        }
        ctx.restoreGState()
    }

    /// `face`: how much of the leaf is turned this way, `-1...1`; the back is darker.
    private func drawLeaf(at center: CGPoint, size: Double, angle: Double, look: Int, face: Double, opacity: Double,
                          in ctx: CGContext) {
        let (front, back) = Self.leafColors[look % Self.leafColors.count]
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)
        ctx.scaleBy(x: 1, y: (face < 0 ? -1 : 1) * max(0.16, abs(face)))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -size * 0.75, y: 0))
        path.addCurve(to: CGPoint(x: size * 0.8, y: 0), control1: CGPoint(x: -size * 0.35, y: -size * 0.62),
                      control2: CGPoint(x: size * 0.35, y: -size * 0.5))
        path.addCurve(to: CGPoint(x: -size * 0.75, y: 0), control1: CGPoint(x: size * 0.35, y: size * 0.5),
                      control2: CGPoint(x: -size * 0.35, y: size * 0.62))
        ctx.addPath(path)
        ctx.setFillColor((face < 0 ? back : front).withAlphaComponent(0.96 * opacity).cgColor)
        ctx.fillPath()
        ctx.setStrokeColor((face < 0 ? front : back).withAlphaComponent(0.8 * opacity).cgColor)
        ctx.setLineWidth(max(0.7, size * 0.08))
        ctx.move(to: CGPoint(x: -size * 1.15, y: size * 0.1))
        ctx.addQuadCurve(to: CGPoint(x: size * 0.6, y: 0), control: CGPoint(x: -size * 0.3, y: -size * 0.04))
        ctx.strokePath()
        ctx.restoreGState()
    }
}
