import AppKit
import CoreGraphics
import WallpaperCore

/// Draws the toys: turning marks under light that stays put, so their spin can be seen.
extension CompanionCanvasView {
    func drawToys(_ box: ToyBox, world: CompanionWorld, in ctx: CGContext) {
        for toy in box.toys where toy.isOut {
            drawToyShadow(toy, world: world, in: ctx)
            // The yarn's end comes out from under it; the balloon's string hangs in front of nothing
            if toy.kind == .yarn { drawThread(toy, in: ctx) }
            ctx.saveGState()
            ctx.translateBy(x: toy.position.x, y: toy.position.y)
            let size = toy.kind == .balloon ? max(0.02, toy.inflation) : 1
            // Flattened along the last blow, and as much wider across it
            ctx.rotate(by: toy.squashAxis)
            ctx.scaleBy(x: (1 - toy.squash) * size, y: (1 + toy.squash * 0.7) * size)
            ctx.rotate(by: -toy.squashAxis)
            switch toy.kind {
            case .beachBall: drawBeachBall(toy, in: ctx)
            case .yarn: drawYarn(toy, in: ctx)
            case .balloon: drawBalloon(toy, in: ctx)
            }
            ctx.restoreGState()
            if toy.kind == .balloon { drawThread(toy, in: ctx) }
        }
    }

    private func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        NSColor(red: red, green: green, blue: blue, alpha: alpha).cgColor
    }

    private func circle(_ radius: Double) -> CGRect {
        CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
    }

    /// On what is under it, softer the higher it is.
    private func drawToyShadow(_ toy: DeskToy, world: CompanionWorld, in ctx: CGContext) {
        guard world.isSolid, let ground = world.ledge(under: CGPoint(x: toy.position.x, y: toy.position.y)) else { return }
        let height = ground.y - toy.position.y - toy.radius
        guard height < 260 else { return }
        let near = 1 - max(0, height) / 260
        let width = toy.radius * (1.1 + 0.7 * (1 - near))
        ctx.setFillColor(rgb(0.03, 0.02, 0.07, 0.34 * near * near))
        ctx.fillEllipse(in: CGRect(x: toy.position.x - width, y: ground.y - 3, width: width * 2, height: 6))
    }

    /// Shade below and a soft light above, over whatever the ball is painted with.
    private func light(_ radius: Double, gloss: CGFloat, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        if let shade = CGGradient(colorsSpace: space, colors: [
            rgb(1, 1, 1, 0.22), rgb(1, 1, 1, 0), rgb(0.05, 0.02, 0.15, 0.42),
        ] as CFArray, locations: [0, 0.45, 1]) {
            ctx.drawRadialGradient(shade, startCenter: CGPoint(x: -radius * 0.35, y: -radius * 0.42), startRadius: 0,
                                   endCenter: CGPoint(x: -radius * 0.1, y: -radius * 0.12), endRadius: radius * 1.18,
                                   options: .drawsAfterEndLocation)
        }
        guard gloss > 0 else { return }
        ctx.setFillColor(rgb(1, 1, 1, gloss))
        ctx.fillEllipse(in: CGRect(x: -radius * 0.55, y: -radius * 0.68, width: radius * 0.46, height: radius * 0.26))
    }

    private func drawBeachBall(_ toy: DeskToy, in ctx: CGContext) {
        let radius = toy.radius
        let colors = [rgb(0.96, 0.33, 0.32), rgb(1, 0.98, 0.94), rgb(1, 0.79, 0.24), rgb(1, 0.98, 0.94),
                      rgb(0.20, 0.62, 0.90), rgb(1, 0.98, 0.94)]
        ctx.saveGState()
        ctx.addEllipse(in: circle(radius))
        ctx.clip()
        ctx.rotate(by: toy.angle)
        // Panels meet off the middle, as on a ball seen a little from the side
        let pole = CGPoint(x: radius * 0.2, y: -radius * 0.24)
        for (i, color) in colors.enumerated() {
            let from = Double(i) / 6 * 2 * .pi, to = Double(i + 1) / 6 * 2 * .pi
            let reach = radius * 2.2
            let path = CGMutablePath()
            path.move(to: pole)
            let bulge = { (angle: Double) in
                CGPoint(x: cos(angle + 0.24) * radius * 0.62, y: sin(angle + 0.24) * radius * 0.62)
            }
            path.addQuadCurve(to: CGPoint(x: cos(from) * reach, y: sin(from) * reach), control: bulge(from))
            path.addArc(center: .zero, radius: reach, startAngle: from, endAngle: to, clockwise: false)
            path.addQuadCurve(to: pole, control: bulge(to))
            ctx.addPath(path)
            ctx.setFillColor(color)
            ctx.fillPath()
        }
        ctx.setFillColor(rgb(1, 1, 1))
        ctx.fillEllipse(in: CGRect(x: pole.x - radius * 0.14, y: pole.y - radius * 0.14, width: radius * 0.28, height: radius * 0.28))
        ctx.rotate(by: -toy.angle)
        light(radius, gloss: 0.55, in: ctx)
        ctx.restoreGState()
    }

    private func drawYarn(_ toy: DeskToy, in ctx: CGContext) {
        let radius = toy.radius
        ctx.saveGState()
        ctx.addEllipse(in: circle(radius))
        ctx.clip()
        ctx.setFillColor(rgb(0.80, 0.25, 0.42))
        ctx.fill(circle(radius))
        ctx.rotate(by: toy.angle)
        ctx.setLineCap(.round)
        // Windings laid over one another, each a band of strands round its own side of the ball
        for (turn, middle) in [(0.2, -0.45), (2.3, -0.4), (4.4, -0.42), (1.2, 0.05)] {
            ctx.saveGState()
            ctx.rotate(by: turn)
            for strand in 0..<5 {
                let y = (middle + Double(strand) * 0.17) * radius
                ctx.setLineWidth(radius * 0.2)
                ctx.setStrokeColor(rgb(0.64, 0.15, 0.32))
                for pass in 0..<2 {
                    ctx.move(to: CGPoint(x: -radius, y: y + radius * 0.25))
                    ctx.addQuadCurve(to: CGPoint(x: radius, y: y + radius * 0.25), control: CGPoint(x: 0, y: y - radius * 0.35))
                    ctx.strokePath()
                    ctx.setLineWidth(radius * 0.13)
                    if pass == 0 { ctx.setStrokeColor(strand % 2 == 0 ? rgb(0.96, 0.47, 0.60) : rgb(0.88, 0.36, 0.50)) }
                }
            }
            ctx.restoreGState()
        }
        ctx.rotate(by: -toy.angle)
        light(radius, gloss: 0, in: ctx)
        ctx.restoreGState()
    }

    private func drawBalloon(_ toy: DeskToy, in ctx: CGContext) {
        let radius = toy.radius
        ctx.rotate(by: toy.angle)
        let body = CGMutablePath()
        // Fuller above, drawn in toward the knot
        body.move(to: CGPoint(x: 0, y: radius * 1.22))
        body.addCurve(to: CGPoint(x: 0, y: -radius * 1.08), control1: CGPoint(x: radius * 0.75, y: radius * 0.86),
                      control2: CGPoint(x: radius * 1.42, y: -radius * 1.06))
        body.addCurve(to: CGPoint(x: 0, y: radius * 1.22), control1: CGPoint(x: -radius * 1.42, y: -radius * 1.06),
                      control2: CGPoint(x: -radius * 0.75, y: radius * 0.86))
        body.closeSubpath()
        ctx.setFillColor(rgb(0.86, 0.27, 0.46))
        ctx.move(to: CGPoint(x: 0, y: radius * 1.16))
        ctx.addLine(to: CGPoint(x: radius * 0.15, y: radius * 1.4))
        ctx.addLine(to: CGPoint(x: -radius * 0.15, y: radius * 1.4))
        ctx.closePath()
        ctx.fillPath()
        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        ctx.setFillColor(rgb(0.98, 0.42, 0.58, 0.94))
        ctx.fill(circle(radius * 1.5))
        light(radius * 1.05, gloss: 0.6, in: ctx)
        ctx.restoreGState()
    }

    private func drawThread(_ toy: DeskToy, in ctx: CGContext) {
        guard let points = toy.cord?.points, points.count > 2, toy.inflation > 0.6 else { return }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for (width, color) in toy.kind == .yarn
            ? [(3.4, rgb(0.55, 0.13, 0.28, 0.9)), (2.0, rgb(0.93, 0.44, 0.56))]
            : [(2.2, rgb(0, 0, 0, 0.22)), (1.1, rgb(1, 1, 1, 0.85))] {
            ctx.setLineWidth(width)
            ctx.setStrokeColor(color)
            ctx.move(to: points[0])
            for i in 1..<points.count - 1 {
                let middle = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
                ctx.addQuadCurve(to: middle, control: points[i])
            }
            ctx.addLine(to: points[points.count - 1])
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}
