import AppKit
import CoreGraphics
import WallpaperCore

extension CompanionCanvasView {
    private struct DragonPalette {
        let bodyStops: [NSColor]
        let bellyAccent: NSColor
        let crestTint: NSColor
        let antlerGold: NSColor
        let auraColor: NSColor
        let trailColor: NSColor
        let pearlCore: NSColor
        let pearlHalo: NSColor

        static func palette(for element: DragonCompanion.Element) -> DragonPalette {
            switch element {
            case .jade:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 0.22, green: 0.90, blue: 0.68, alpha: 1),
                        NSColor(red: 0.08, green: 0.64, blue: 0.52, alpha: 1),
                        NSColor(red: 0.04, green: 0.38, blue: 0.34, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.84, green: 0.99, blue: 0.88, alpha: 0.9),
                    crestTint: NSColor(red: 0.52, green: 1.0, blue: 0.84, alpha: 0.85),
                    antlerGold: NSColor(red: 1.0, green: 0.88, blue: 0.46, alpha: 1),
                    auraColor: NSColor(red: 0.36, green: 0.96, blue: 0.74, alpha: 1),
                    trailColor: NSColor(red: 0.64, green: 1.0, blue: 0.86, alpha: 1),
                    pearlCore: NSColor(red: 0.94, green: 1.0, blue: 0.96, alpha: 1),
                    pearlHalo: NSColor(red: 0.38, green: 0.98, blue: 0.78, alpha: 0.85)
                )
            case .azure:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 0.32, green: 0.76, blue: 1.0, alpha: 1),
                        NSColor(red: 0.14, green: 0.46, blue: 0.92, alpha: 1),
                        NSColor(red: 0.08, green: 0.24, blue: 0.62, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.86, green: 0.96, blue: 1.0, alpha: 0.9),
                    crestTint: NSColor(red: 0.58, green: 0.92, blue: 1.0, alpha: 0.86),
                    antlerGold: NSColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 1),
                    auraColor: NSColor(red: 0.36, green: 0.82, blue: 1.0, alpha: 1),
                    trailColor: NSColor(red: 0.62, green: 0.92, blue: 1.0, alpha: 1),
                    pearlCore: NSColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 1),
                    pearlHalo: NSColor(red: 0.40, green: 0.86, blue: 1.0, alpha: 0.85)
                )
            case .crimson:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 1.0, green: 0.46, blue: 0.24, alpha: 1),
                        NSColor(red: 0.86, green: 0.20, blue: 0.16, alpha: 1),
                        NSColor(red: 0.54, green: 0.08, blue: 0.10, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 1.0, green: 0.86, blue: 0.48, alpha: 0.92),
                    crestTint: NSColor(red: 1.0, green: 0.68, blue: 0.26, alpha: 0.86),
                    antlerGold: NSColor(red: 1.0, green: 0.86, blue: 0.34, alpha: 1),
                    auraColor: NSColor(red: 1.0, green: 0.54, blue: 0.22, alpha: 1),
                    trailColor: NSColor(red: 1.0, green: 0.76, blue: 0.38, alpha: 1),
                    pearlCore: NSColor(red: 1.0, green: 0.96, blue: 0.84, alpha: 1),
                    pearlHalo: NSColor(red: 1.0, green: 0.66, blue: 0.24, alpha: 0.86)
                )
            case .lunar:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 0.78, green: 0.72, blue: 1.0, alpha: 1),
                        NSColor(red: 0.48, green: 0.40, blue: 0.88, alpha: 1),
                        NSColor(red: 0.24, green: 0.20, blue: 0.58, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.94, green: 0.92, blue: 1.0, alpha: 0.92),
                    crestTint: NSColor(red: 0.84, green: 0.78, blue: 1.0, alpha: 0.86),
                    antlerGold: NSColor(red: 0.95, green: 0.94, blue: 1.0, alpha: 1),
                    auraColor: NSColor(red: 0.70, green: 0.58, blue: 1.0, alpha: 1),
                    trailColor: NSColor(red: 0.86, green: 0.80, blue: 1.0, alpha: 1),
                    pearlCore: NSColor(red: 0.98, green: 0.97, blue: 1.0, alpha: 1),
                    pearlHalo: NSColor(red: 0.74, green: 0.62, blue: 1.0, alpha: 0.86)
                )
            case .sakura:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 1.0, green: 0.68, blue: 0.82, alpha: 1),
                        NSColor(red: 0.92, green: 0.44, blue: 0.66, alpha: 1),
                        NSColor(red: 0.64, green: 0.24, blue: 0.46, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 1.0, green: 0.95, blue: 0.97, alpha: 0.94),
                    crestTint: NSColor(red: 1.0, green: 0.84, blue: 0.92, alpha: 0.86),
                    antlerGold: NSColor(red: 1.0, green: 0.90, blue: 0.62, alpha: 1),
                    auraColor: NSColor(red: 1.0, green: 0.66, blue: 0.82, alpha: 1),
                    trailColor: NSColor(red: 1.0, green: 0.84, blue: 0.92, alpha: 1),
                    pearlCore: NSColor(red: 1.0, green: 0.97, blue: 0.98, alpha: 1),
                    pearlHalo: NSColor(red: 1.0, green: 0.62, blue: 0.78, alpha: 0.86)
                )
            }
        }
    }

    func drawPearls(_ pearls: [DragonCompanion.Pearl], element: DragonCompanion.Element, scale: Double, in ctx: CGContext) {
        let palette = DragonPalette.palette(for: element)
        let space = CGColorSpaceCreateDeviceRGB()

        for pearl in pearls {
            let fade = pearl.age > 18.0 ? max(0, 1.0 - (pearl.age - 18.0) / 2.0) : 1.0
            let bob = sin(pearl.age * 3.8 + pearl.orbitPhase) * 3.5 * scale
            let center = CGPoint(x: pearl.position.x, y: pearl.position.y + bob)
            let haloRadius = 24 * scale * (0.92 + 0.08 * sin(pearl.age * 6.0))

            if let grad = CGGradient(
                colorsSpace: space,
                colors: [
                    palette.pearlCore.withAlphaComponent(0.95 * fade).cgColor,
                    palette.pearlHalo.withAlphaComponent(0.45 * fade).cgColor,
                    palette.pearlHalo.withAlphaComponent(0).cgColor,
                ] as CFArray,
                locations: [0, 0.42, 1]
            ) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0,
                                       endCenter: center, endRadius: haloRadius, options: [])
            }

            ctx.setFillColor(palette.pearlCore.withAlphaComponent(fade).cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 5.5 * scale, y: center.y - 5.5 * scale,
                                       width: 11 * scale, height: 11 * scale))

            // Two tiny orbiting starlight sparks
            for k in 0..<2 {
                let ang = pearl.age * 4.2 + pearl.orbitPhase + Double(k) * .pi
                let sp = CGPoint(x: center.x + cos(ang) * 13 * scale, y: center.y + sin(ang) * 13 * scale)
                drawStar(at: sp, size: 5.5 * scale, color: palette.antlerGold.withAlphaComponent(0.85 * fade), in: ctx)
            }
        }
    }

    func drawDragon(_ dragon: DragonCompanion, scale: Double, in ctx: CGContext) {
        let palette = DragonPalette.palette(for: dragon.element)
        drawDragonTrail(dragon.trail, palette: palette, scale: scale, in: ctx)

        let spine = dragon.spine
        guard spine.count >= DragonCompanion.segmentCount else { return }

        let widthProfile: [Double] = [
            0.55, 0.72, 0.92, 1.00, 0.98, 0.92, 0.85, 0.78,
            0.70, 0.62, 0.54, 0.45, 0.36, 0.27, 0.18, 0.10,
        ]
        let maxHalf = 13.0 * scale

        var leftPts: [CGPoint] = []
        var rightPts: [CGPoint] = []
        leftPts.reserveCapacity(spine.count)
        rightPts.reserveCapacity(spine.count)

        for i in spine.indices {
            let cur = spine[i]
            let prev = i > 0 ? spine[i - 1] : cur
            let next = i + 1 < spine.count ? spine[i + 1] : cur
            let tx = (i == 0) ? cos(dragon.angle) : (i == spine.count - 1 ? prev.x - cur.x : prev.x - next.x)
            let ty = (i == 0) ? sin(dragon.angle) : (i == spine.count - 1 ? prev.y - cur.y : prev.y - next.y)
            let len = max(0.001, hypot(tx, ty))
            let nx = -ty / len
            let ny = tx / len
            let w = widthProfile[min(i, widthProfile.count - 1)] * maxHalf
            leftPts.append(CGPoint(x: cur.x + nx * w, y: cur.y + ny * w))
            rightPts.append(CGPoint(x: cur.x - nx * w, y: cur.y - ny * w))
        }

        let bodyPath = CGMutablePath()
        bodyPath.move(to: rightPts[0])
        bodyPath.addLine(to: leftPts[0])
        for i in 1..<leftPts.count {
            let prev = leftPts[i - 1]
            let cur = leftPts[i]
            let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
            bodyPath.addQuadCurve(to: mid, control: prev)
        }
        bodyPath.addLine(to: leftPts[leftPts.count - 1])
        bodyPath.addLine(to: rightPts[rightPts.count - 1])
        for i in stride(from: rightPts.count - 2, through: 0, by: -1) {
            let prev = rightPts[i + 1]
            let cur = rightPts[i]
            let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
            bodyPath.addQuadCurve(to: mid, control: prev)
        }
        bodyPath.closeSubpath()

        // Soft cloud shadow beneath dragon
        ctx.saveGState()
        ctx.translateBy(x: 12 * scale, y: 18 * scale)
        ctx.addPath(bodyPath)
        ctx.setFillColor(NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 0.30).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Ambient elemental aura around head & shoulders
        let space = CGColorSpaceCreateDeviceRGB()
        if let aura = CGGradient(
            colorsSpace: space,
            colors: [
                palette.auraColor.withAlphaComponent(dragon.surgeTimer > 0 ? 0.28 : 0.16).cgColor,
                palette.auraColor.withAlphaComponent(0).cgColor,
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(aura, startCenter: spine[1], startRadius: 0,
                                   endCenter: spine[1], endRadius: 68 * scale, options: [])
        }

        // Flowing cloud-tassel limb fins at joints 4 and 10 tilted subtly by turn curvature
        let turnLean = min(0.32, max(-0.32, dragon.angularVelocity * 0.16))
        drawDragonLimbs(at: spine, index: 4, span: 19 * scale, wave: dragon.wavePhase, turnLean: turnLean, palette: palette, in: ctx)
        drawDragonLimbs(at: spine, index: 10, span: 15 * scale, wave: dragon.wavePhase + 1.4, turnLean: turnLean * 0.65, palette: palette, in: ctx)

        // Tail plume & dorsal ridge ribbon
        let tailTip = spine[spine.count - 1]
        let tailPre = spine[spine.count - 2]
        let tailDir = atan2(tailTip.y - tailPre.y, tailTip.x - tailPre.x)
        let plume = CGMutablePath()
        plume.move(to: tailTip)
        plume.addQuadCurve(
            to: CGPoint(x: tailTip.x + cos(tailDir + 0.35) * 26 * scale, y: tailTip.y + sin(tailDir + 0.35) * 26 * scale),
            control: CGPoint(x: tailTip.x + cos(tailDir + 0.12) * 14 * scale, y: tailTip.y + sin(tailDir + 0.12) * 14 * scale)
        )
        plume.addQuadCurve(
            to: CGPoint(x: tailTip.x + cos(tailDir - 0.35) * 26 * scale, y: tailTip.y + sin(tailDir - 0.35) * 26 * scale),
            control: CGPoint(x: tailTip.x + cos(tailDir) * 20 * scale, y: tailTip.y + sin(tailDir) * 20 * scale)
        )
        plume.closeSubpath()
        ctx.setFillColor(palette.crestTint.cgColor)
        ctx.addPath(plume)
        ctx.fillPath()

        // Main clipped serpentine body gradient + scale crescents
        ctx.saveGState()
        ctx.addPath(bodyPath)
        ctx.clip()
        if let bodyGrad = CGGradient(
            colorsSpace: space,
            colors: palette.bodyStops.map(\.cgColor) as CFArray,
            locations: [0, 0.5, 1]
        ) {
            ctx.drawLinearGradient(
                bodyGrad,
                start: spine[0],
                end: tailTip,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        // Subtle glowing belly / scale highlights along joints
        ctx.setFillColor(palette.bellyAccent.withAlphaComponent(0.32).cgColor)
        for j in 2..<spine.count - 1 {
            let r = widthProfile[j] * maxHalf * 0.42
            ctx.fillEllipse(in: CGRect(x: spine[j].x - r, y: spine[j].y - r, width: r * 2, height: r * 2))
        }
        ctx.restoreGState()

        // Dorsal crest spine ridge
        ctx.saveGState()
        ctx.setStrokeColor(palette.crestTint.cgColor)
        ctx.setLineWidth(CGFloat(2.8 * scale))
        ctx.setLineCap(.round)
        ctx.move(to: spine[1])
        for j in 2..<spine.count { ctx.addLine(to: spine[j]) }
        ctx.strokePath()
        ctx.restoreGState()

        // Sculpted Eastern Dragon Head
        drawDragonHead(dragon, palette: palette, scale: scale, in: ctx)
    }

    private func drawDragonTrail(_ trail: [DragonCompanion.TrailMote], palette: DragonPalette, scale: Double, in ctx: CGContext) {
        guard trail.count >= 2 else { return }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for i in 1..<trail.count {
            let a = trail[i - 1]
            let b = trail[i]
            let life = max(0, 1.0 - b.age / max(0.01, b.duration))
            let t = Double(i) / Double(trail.count - 1)
            let alpha = life * life * t * 0.48
            guard alpha > 0.01 else { continue }
            ctx.setStrokeColor(palette.trailColor.withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(CGFloat((2.5 + 7.5 * t) * life * scale))
            ctx.move(to: a.position)
            ctx.addLine(to: b.position)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawDragonLimbs(at spine: [CGPoint], index: Int, span: Double, wave: Double,
                                 turnLean: Double, palette: DragonPalette, in ctx: CGContext) {
        guard index > 0 && index < spine.count else { return }
        let p = spine[index]
        let fwd = atan2(spine[index - 1].y - p.y, spine[index - 1].x - p.x)
        let row = sin(wave) * 0.18
        for sign in [-1.0, 1.0] {
            let limbAng = fwd + sign * (2.05 + row) - turnLean
            let limb = CGMutablePath()
            limb.move(to: p)
            limb.addQuadCurve(
                to: CGPoint(x: p.x + cos(limbAng) * span, y: p.y + sin(limbAng) * span),
                control: CGPoint(x: p.x + cos(limbAng - sign * 0.4) * span * 0.65,
                                 y: p.y + sin(limbAng - sign * 0.4) * span * 0.65)
            )
            limb.addQuadCurve(
                to: CGPoint(x: p.x - cos(fwd) * span * 0.35, y: p.y - sin(fwd) * span * 0.35),
                control: CGPoint(x: p.x + cos(limbAng + sign * 0.25) * span * 0.65,
                                 y: p.y + sin(limbAng + sign * 0.25) * span * 0.65)
            )
            limb.closeSubpath()
            ctx.setFillColor(palette.crestTint.withAlphaComponent(0.68).cgColor)
            ctx.addPath(limb)
            ctx.fillPath()
        }
    }

    private func drawDragonHead(_ dragon: DragonCompanion, palette: DragonPalette, scale: Double, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: dragon.position.x, y: dragon.position.y)
        ctx.rotate(by: dragon.angle)
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        // Flowing mane tufts trailing smoothly behind turns
        let maneTrail = min(7.0, max(-7.0, -dragon.angularVelocity * 3.8))
        let mane = CGMutablePath()
        mane.move(to: CGPoint(x: -6, y: -11))
        mane.addQuadCurve(to: CGPoint(x: -22, y: -14 + maneTrail), control: CGPoint(x: -14, y: -17 + maneTrail * 0.5))
        mane.addQuadCurve(to: CGPoint(x: -15, y: maneTrail * 0.6), control: CGPoint(x: -20, y: -6 + maneTrail * 0.7))
        mane.addQuadCurve(to: CGPoint(x: -22, y: 14 + maneTrail), control: CGPoint(x: -20, y: 6 + maneTrail * 0.7))
        mane.addQuadCurve(to: CGPoint(x: -6, y: 11), control: CGPoint(x: -14, y: 17 + maneTrail * 0.5))
        mane.closeSubpath()
        ctx.setFillColor(palette.crestTint.cgColor)
        ctx.addPath(mane)
        ctx.fillPath()

        // Swept forked celestial antlers
        ctx.setStrokeColor(palette.antlerGold.cgColor)
        ctx.setLineWidth(2.4)
        ctx.setLineCap(.round)
        for sign in [-1.0, 1.0] {
            ctx.move(to: CGPoint(x: -2, y: sign * 6))
            ctx.addCurve(
                to: CGPoint(x: -28, y: sign * 18),
                control1: CGPoint(x: -11, y: sign * 14),
                control2: CGPoint(x: -20, y: sign * 12)
            )
            ctx.move(to: CGPoint(x: -14, y: sign * 13))
            ctx.addLine(to: CGPoint(x: -18, y: sign * 21))
        }
        ctx.strokePath()

        // Sculpted noble dragon snout & cranium
        let head = CGMutablePath()
        head.move(to: CGPoint(x: -10, y: -9))
        head.addCurve(to: CGPoint(x: 16, y: -5.5), control1: CGPoint(x: 0, y: -11), control2: CGPoint(x: 9, y: -7))
        head.addQuadCurve(to: CGPoint(x: 24, y: 0), control: CGPoint(x: 24, y: -4.5))
        head.addQuadCurve(to: CGPoint(x: 16, y: 5.5), control: CGPoint(x: 24, y: 4.5))
        head.addCurve(to: CGPoint(x: -10, y: 9), control1: CGPoint(x: 9, y: 7), control2: CGPoint(x: 0, y: 11))
        head.closeSubpath()

        ctx.setFillColor(palette.bodyStops[0].cgColor)
        ctx.addPath(head)
        ctx.fillPath()
        ctx.setStrokeColor(palette.bellyAccent.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(head)
        ctx.strokePath()

        // Long streaming sinusoidal whiskers trailing turn inertia
        let whiskerWave = sin(dragon.wavePhase * 1.4) * 5.0
        let turnSweep = min(10.0, max(-10.0, -dragon.angularVelocity * 5.2))
        ctx.setStrokeColor(palette.antlerGold.withAlphaComponent(0.88).cgColor)
        ctx.setLineWidth(1.5)
        for sign in [-1.0, 1.0] {
            ctx.move(to: CGPoint(x: 18, y: sign * 4.2))
            ctx.addCurve(
                to: CGPoint(x: -18, y: sign * 19 + whiskerWave * sign + turnSweep),
                control1: CGPoint(x: 10, y: sign * 16 + turnSweep * 0.35),
                control2: CGPoint(x: -4, y: sign * 12 - whiskerWave * sign + turnSweep * 0.7)
            )
        }
        ctx.strokePath()

        // Luminous eyes
        for sign in [-1.0, 1.0] {
            ctx.setFillColor(palette.antlerGold.cgColor)
            ctx.fillEllipse(in: CGRect(x: 3.5, y: sign * 4.8 - 2.2, width: 5.0, height: 4.4))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: 5.2, y: sign * 4.8 - 1.1, width: 1.8, height: 2.0))
        }
        ctx.restoreGState()
    }
}
