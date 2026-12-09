import AppKit
import CoreGraphics
import WallpaperCore

extension CompanionCanvasView {
    private struct ButterflyPalette {
        let primary: NSColor
        let secondary: NSColor
        let border: NSColor
        let vein: NSColor
        let spot: NSColor
        let body: NSColor
        let alpha: Double
        let membraneAlpha: Double

        static func palette(for species: ButterflyCompanion.Species) -> ButterflyPalette {
            switch species {
            case .morpho:
                return ButterflyPalette(
                    primary: NSColor(red: 0.08, green: 0.50, blue: 0.96, alpha: 1),
                    secondary: NSColor(red: 0.42, green: 0.90, blue: 1.0, alpha: 1),
                    border: NSColor(red: 0.05, green: 0.09, blue: 0.22, alpha: 0.94),
                    vein: NSColor(red: 0.06, green: 0.14, blue: 0.34, alpha: 0.44),
                    spot: NSColor(red: 0.88, green: 0.97, blue: 1.0, alpha: 0.95),
                    body: NSColor(red: 0.09, green: 0.12, blue: 0.22, alpha: 1),
                    alpha: 0.93,
                    membraneAlpha: 0.93
                )
            case .monarch:
                return ButterflyPalette(
                    primary: NSColor(red: 0.96, green: 0.40, blue: 0.07, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1),
                    border: NSColor(red: 0.09, green: 0.07, blue: 0.06, alpha: 0.96),
                    vein: NSColor(red: 0.09, green: 0.07, blue: 0.06, alpha: 0.88),
                    spot: NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 0.96),
                    body: NSColor(red: 0.11, green: 0.09, blue: 0.08, alpha: 1),
                    alpha: 0.95,
                    membraneAlpha: 0.95
                )
            case .luna:
                return ButterflyPalette(
                    primary: NSColor(red: 0.54, green: 0.92, blue: 0.67, alpha: 1),
                    secondary: NSColor(red: 0.88, green: 0.99, blue: 0.85, alpha: 1),
                    border: NSColor(red: 0.54, green: 0.22, blue: 0.38, alpha: 0.86),
                    vein: NSColor(red: 0.40, green: 0.74, blue: 0.50, alpha: 0.45),
                    spot: NSColor(red: 1.0, green: 0.84, blue: 0.36, alpha: 0.95),
                    body: NSColor(red: 0.94, green: 0.96, blue: 0.92, alpha: 1),
                    alpha: 0.92,
                    membraneAlpha: 0.92
                )
            case .swallowtail:
                return ButterflyPalette(
                    primary: NSColor(red: 0.99, green: 0.64, blue: 0.80, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.94, blue: 0.96, alpha: 1),
                    border: NSColor(red: 0.30, green: 0.11, blue: 0.22, alpha: 0.92),
                    vein: NSColor(red: 0.36, green: 0.15, blue: 0.26, alpha: 0.46),
                    spot: NSColor(red: 1.0, green: 0.40, blue: 0.58, alpha: 0.94),
                    body: NSColor(red: 0.22, green: 0.11, blue: 0.17, alpha: 1),
                    alpha: 0.93,
                    membraneAlpha: 0.93
                )
            case .glasswing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.86, green: 0.95, blue: 1.0, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.90, blue: 0.95, alpha: 1),
                    border: NSColor(red: 0.44, green: 0.22, blue: 0.18, alpha: 0.90),
                    vein: NSColor(red: 0.44, green: 0.22, blue: 0.18, alpha: 0.72),
                    spot: NSColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 0.90),
                    body: NSColor(red: 0.26, green: 0.15, blue: 0.13, alpha: 1),
                    alpha: 0.88,
                    membraneAlpha: 0.22
                )
            case .amberwing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.92, green: 0.46, blue: 0.12, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.80, blue: 0.26, alpha: 1),
                    border: NSColor(red: 0.22, green: 0.10, blue: 0.05, alpha: 0.92),
                    vein: NSColor(red: 0.24, green: 0.11, blue: 0.06, alpha: 0.68),
                    spot: NSColor(red: 1.0, green: 0.95, blue: 0.76, alpha: 0.94),
                    body: NSColor(red: 0.20, green: 0.11, blue: 0.07, alpha: 1),
                    alpha: 0.93,
                    membraneAlpha: 0.93
                )
            }
        }
    }

    func drawBlossoms(_ blossoms: [ButterflyCompanion.Blossom], scale: Double, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        let petalPalettes: [(inner: NSColor, outer: NSColor)] = [
            (NSColor(red: 0.98, green: 0.46, blue: 0.68, alpha: 1), NSColor(red: 1.0, green: 0.86, blue: 0.92, alpha: 1)),
            (NSColor(red: 0.98, green: 0.70, blue: 0.24, alpha: 1), NSColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 1)),
            (NSColor(red: 0.68, green: 0.54, blue: 0.98, alpha: 1), NSColor(red: 0.92, green: 0.88, blue: 1.0, alpha: 1)),
            (NSColor(red: 0.98, green: 0.56, blue: 0.44, alpha: 1), NSColor(red: 1.0, green: 0.88, blue: 0.82, alpha: 1)),
        ]
        for blossom in blossoms {
            let bloomIn = smoothstep(0.0, 0.35, blossom.age)
            let fadeOut = blossom.age > 14.0 ? max(0, 1.0 - (blossom.age - 14.0) / 2.0) : 1.0
            let s = scale * bloomIn * 1.85
            guard s > 0.02, fadeOut > 0.01 else { continue }

            let recoilScale = max(0.86, min(1.06, 1.0 - 0.08 * blossom.recoil))
            let dipY = blossom.recoil * 2.6 * scale
            let shadowScale = 1.0 - 0.04 * blossom.recoil

            let pal = petalPalettes[abs(blossom.tintIndex) % petalPalettes.count]
            ctx.saveGState()
            ctx.translateBy(x: blossom.position.x, y: blossom.position.y)

            ctx.setFillColor(NSColor.black.withAlphaComponent((0.18 + max(0, blossom.recoil) * 0.05) * fadeOut).cgColor)
            ctx.fillEllipse(in: CGRect(x: -15 * s * shadowScale, y: -12 * s * shadowScale,
                                       width: 30 * s * shadowScale, height: 30 * s * shadowScale))

            ctx.translateBy(x: 0, y: dipY)
            ctx.rotate(by: blossom.rotation + blossom.swayAngle)
            ctx.scaleBy(x: CGFloat(recoilScale), y: CGFloat(recoilScale))

            let haloAlpha = blossom.isOccupied ? 0.34 : 0.24
            if let halo = CGGradient(
                colorsSpace: space,
                colors: [
                    pal.inner.withAlphaComponent(haloAlpha * fadeOut).cgColor,
                    pal.outer.withAlphaComponent(0).cgColor,
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(halo, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: (blossom.isOccupied ? 26 : 24) * s, options: [])
            }

            let count = max(5, blossom.petalCount)
            for idx in 0..<count {
                let ang = Double(idx) / Double(count) * 2.0 * .pi
                ctx.saveGState()
                ctx.rotate(by: ang)

                let petal = CGMutablePath()
                petal.move(to: .zero)
                petal.addCurve(
                    to: CGPoint(x: 2.0 * s, y: -17.5 * s),
                    control1: CGPoint(x: 9.5 * s, y: -5.0 * s),
                    control2: CGPoint(x: 7.5 * s, y: -16.5 * s)
                )
                petal.addLine(to: CGPoint(x: 0, y: -15.2 * s))
                petal.addLine(to: CGPoint(x: -2.0 * s, y: -17.5 * s))
                petal.addCurve(
                    to: .zero,
                    control1: CGPoint(x: -7.5 * s, y: -16.5 * s),
                    control2: CGPoint(x: -9.5 * s, y: -5.0 * s)
                )
                petal.closeSubpath()

                ctx.saveGState()
                ctx.addPath(petal)
                ctx.clip()
                if let pGrad = CGGradient(
                    colorsSpace: space,
                    colors: [
                        pal.inner.withAlphaComponent(0.92 * fadeOut).cgColor,
                        pal.outer.withAlphaComponent(0.86 * fadeOut).cgColor,
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawLinearGradient(pGrad, start: .zero, end: CGPoint(x: 0, y: -18 * s), options: [])
                }
                ctx.restoreGState()

                ctx.setStrokeColor(pal.inner.withAlphaComponent(0.28 * fadeOut).cgColor)
                ctx.setLineWidth(CGFloat(0.7 * s))
                ctx.addPath(petal)
                ctx.strokePath()
                ctx.restoreGState()
            }

            ctx.setStrokeColor(NSColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 0.85 * fadeOut).cgColor)
            ctx.setLineWidth(CGFloat(0.9 * s))
            for st in 0..<8 {
                let a = Double(st) * (.pi / 4.0) + 0.2
                let tip = CGPoint(x: cos(a) * 7.2 * s, y: sin(a) * 7.2 * s)
                ctx.move(to: .zero)
                ctx.addLine(to: tip)
                ctx.strokePath()
                ctx.setFillColor(NSColor(red: 1.0, green: 0.94, blue: 0.56, alpha: 0.92 * fadeOut).cgColor)
                ctx.fillEllipse(in: CGRect(x: tip.x - 1.2 * s, y: tip.y - 1.2 * s, width: 2.4 * s, height: 2.4 * s))
            }

            if blossom.isOccupied {
                ctx.setFillColor(NSColor(red: 1.0, green: 0.92, blue: 0.52, alpha: 0.36 * fadeOut).cgColor)
                ctx.fillEllipse(in: CGRect(x: -5.4 * s, y: -5.4 * s, width: 10.8 * s, height: 10.8 * s))
            }
            ctx.setFillColor(NSColor(red: 0.98, green: 0.78, blue: 0.24, alpha: 0.96 * fadeOut).cgColor)
            ctx.fillEllipse(in: CGRect(x: -3.5 * s, y: -3.5 * s, width: 7.0 * s, height: 7.0 * s))
            ctx.restoreGState()
        }
    }

    func drawButterflies(_ butterflies: [ButterflyCompanion.Butterfly], scale: Double, in ctx: CGContext) {
        for butterfly in butterflies {
            drawButterfly(butterfly, scale: scale, in: ctx)
        }
    }

    private func makeWingPaths(shape: ButterflyCompanion.Species.WingShape, span: Double)
        -> (forewing: CGMutablePath, hindwing: CGMutablePath)
    {
        let forewing = CGMutablePath()
        forewing.move(to: CGPoint(x: 0, y: -span * 0.15))
        switch shape {
        case .classic:
            forewing.addCurve(
                to: CGPoint(x: span * 0.92, y: -span * 0.50),
                control1: CGPoint(x: span * 0.30, y: -span * 0.66),
                control2: CGPoint(x: span * 0.76, y: -span * 0.72)
            )
            forewing.addCurve(
                to: CGPoint(x: span * 0.74, y: span * 0.04),
                control1: CGPoint(x: span * 0.96, y: -span * 0.26),
                control2: CGPoint(x: span * 0.88, y: -span * 0.04)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.10),
                control1: CGPoint(x: span * 0.54, y: span * 0.12),
                control2: CGPoint(x: span * 0.28, y: span * 0.14)
            )
        case .swallowtail:
            forewing.addCurve(
                to: CGPoint(x: span * 0.90, y: -span * 0.52),
                control1: CGPoint(x: span * 0.30, y: -span * 0.66),
                control2: CGPoint(x: span * 0.76, y: -span * 0.70)
            )
            forewing.addCurve(
                to: CGPoint(x: span * 0.72, y: span * 0.04),
                control1: CGPoint(x: span * 0.94, y: -span * 0.28),
                control2: CGPoint(x: span * 0.86, y: -span * 0.06)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.09),
                control1: CGPoint(x: span * 0.52, y: span * 0.10),
                control2: CGPoint(x: span * 0.26, y: span * 0.13)
            )
        case .delicate:
            forewing.addCurve(
                to: CGPoint(x: span * 0.88, y: -span * 0.40),
                control1: CGPoint(x: span * 0.26, y: -span * 0.54),
                control2: CGPoint(x: span * 0.72, y: -span * 0.60)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.09),
                control1: CGPoint(x: span * 0.88, y: -span * 0.02),
                control2: CGPoint(x: span * 0.42, y: span * 0.13)
            )
        }
        forewing.closeSubpath()

        let hindwing = CGMutablePath()
        hindwing.move(to: CGPoint(x: 0, y: span * 0.02))
        switch shape {
        case .classic:
            hindwing.addCurve(
                to: CGPoint(x: span * 0.68, y: span * 0.24),
                control1: CGPoint(x: span * 0.52, y: -span * 0.02),
                control2: CGPoint(x: span * 0.72, y: span * 0.09)
            )
            hindwing.addQuadCurve(
                to: CGPoint(x: span * 0.54, y: span * 0.46),
                control: CGPoint(x: span * 0.68, y: span * 0.38)
            )
            hindwing.addCurve(
                to: CGPoint(x: 0, y: span * 0.34),
                control1: CGPoint(x: span * 0.36, y: span * 0.60),
                control2: CGPoint(x: span * 0.14, y: span * 0.52)
            )
        case .swallowtail:
            hindwing.addCurve(
                to: CGPoint(x: span * 0.62, y: span * 0.30),
                control1: CGPoint(x: span * 0.50, y: -span * 0.02),
                control2: CGPoint(x: span * 0.70, y: span * 0.14)
            )
            hindwing.addCurve(
                to: CGPoint(x: span * 0.40, y: span * 0.82),
                control1: CGPoint(x: span * 0.56, y: span * 0.50),
                control2: CGPoint(x: span * 0.52, y: span * 0.68)
            )
            hindwing.addCurve(
                to: CGPoint(x: span * 0.28, y: span * 0.46),
                control1: CGPoint(x: span * 0.34, y: span * 0.72),
                control2: CGPoint(x: span * 0.31, y: span * 0.56)
            )
            hindwing.addQuadCurve(
                to: CGPoint(x: 0, y: span * 0.34),
                control: CGPoint(x: span * 0.14, y: span * 0.48)
            )
        case .delicate:
            hindwing.addCurve(
                to: CGPoint(x: span * 0.56, y: span * 0.38),
                control1: CGPoint(x: span * 0.48, y: 0),
                control2: CGPoint(x: span * 0.64, y: span * 0.22)
            )
            hindwing.addCurve(
                to: CGPoint(x: 0, y: span * 0.28),
                control1: CGPoint(x: span * 0.34, y: span * 0.52),
                control2: CGPoint(x: span * 0.12, y: span * 0.42)
            )
        }
        hindwing.closeSubpath()
        return (forewing, hindwing)
    }

    /// Open outer apical & trailing edge curve strictly away from the wing root (`x = 0`),
    /// so dark marginal bands never paint thick dark bars down the thorax.
    private func makeOuterMarginPath(shape: ButterflyCompanion.Species.WingShape, isForewing: Bool, span: Double) -> CGMutablePath {
        let p = CGMutablePath()
        if isForewing {
            switch shape {
            case .classic:
                p.move(to: CGPoint(x: span * 0.64, y: -span * 0.62))
                p.addCurve(
                    to: CGPoint(x: span * 0.92, y: -span * 0.50),
                    control1: CGPoint(x: span * 0.78, y: -span * 0.64),
                    control2: CGPoint(x: span * 0.88, y: -span * 0.56)
                )
                p.addCurve(
                    to: CGPoint(x: span * 0.74, y: span * 0.04),
                    control1: CGPoint(x: span * 0.96, y: -span * 0.26),
                    control2: CGPoint(x: span * 0.88, y: -span * 0.04)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.48, y: span * 0.10),
                    control: CGPoint(x: span * 0.62, y: span * 0.10)
                )
            case .swallowtail:
                p.move(to: CGPoint(x: span * 0.64, y: -span * 0.62))
                p.addCurve(
                    to: CGPoint(x: span * 0.90, y: -span * 0.52),
                    control1: CGPoint(x: span * 0.76, y: -span * 0.64),
                    control2: CGPoint(x: span * 0.86, y: -span * 0.58)
                )
                p.addCurve(
                    to: CGPoint(x: span * 0.72, y: span * 0.04),
                    control1: CGPoint(x: span * 0.94, y: -span * 0.28),
                    control2: CGPoint(x: span * 0.86, y: -span * 0.06)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.46, y: span * 0.09),
                    control: CGPoint(x: span * 0.60, y: span * 0.09)
                )
            case .delicate:
                p.move(to: CGPoint(x: span * 0.42, y: -span * 0.50))
                p.addCurve(
                    to: CGPoint(x: span * 0.88, y: -span * 0.40),
                    control1: CGPoint(x: span * 0.68, y: -span * 0.56),
                    control2: CGPoint(x: span * 0.84, y: -span * 0.50)
                )
                p.addCurve(
                    to: CGPoint(x: span * 0.34, y: span * 0.08),
                    control1: CGPoint(x: span * 0.88, y: -span * 0.02),
                    control2: CGPoint(x: span * 0.54, y: span * 0.08)
                )
            }
        } else {
            switch shape {
            case .classic:
                p.move(to: CGPoint(x: span * 0.54, y: span * 0.06))
                p.addCurve(
                    to: CGPoint(x: span * 0.68, y: span * 0.24),
                    control1: CGPoint(x: span * 0.66, y: span * 0.10),
                    control2: CGPoint(x: span * 0.72, y: span * 0.16)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.54, y: span * 0.46),
                    control: CGPoint(x: span * 0.68, y: span * 0.38)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.16, y: span * 0.48),
                    control: CGPoint(x: span * 0.36, y: span * 0.58)
                )
            case .swallowtail:
                p.move(to: CGPoint(x: span * 0.52, y: span * 0.08))
                p.addCurve(
                    to: CGPoint(x: span * 0.62, y: span * 0.30),
                    control1: CGPoint(x: span * 0.64, y: span * 0.14),
                    control2: CGPoint(x: span * 0.68, y: span * 0.22)
                )
                p.addCurve(
                    to: CGPoint(x: span * 0.40, y: span * 0.82),
                    control1: CGPoint(x: span * 0.56, y: span * 0.50),
                    control2: CGPoint(x: span * 0.52, y: span * 0.68)
                )
                p.addCurve(
                    to: CGPoint(x: span * 0.28, y: span * 0.46),
                    control1: CGPoint(x: span * 0.34, y: span * 0.72),
                    control2: CGPoint(x: span * 0.31, y: span * 0.56)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.08, y: span * 0.39),
                    control: CGPoint(x: span * 0.18, y: span * 0.46)
                )
            case .delicate:
                p.move(to: CGPoint(x: span * 0.44, y: span * 0.08))
                p.addCurve(
                    to: CGPoint(x: span * 0.56, y: span * 0.38),
                    control1: CGPoint(x: span * 0.58, y: span * 0.16),
                    control2: CGPoint(x: span * 0.62, y: span * 0.28)
                )
                p.addQuadCurve(
                    to: CGPoint(x: span * 0.16, y: span * 0.38),
                    control: CGPoint(x: span * 0.36, y: span * 0.50)
                )
            }
        }
        return p
    }

    private func wingTransform(side: Double, openness: Double, bankAngle: Double) -> (transform: CGAffineTransform, flapAngle: Double) {
        let clamped = min(1.0, max(0.14, openness))
        let flapAngle = acos(clamped)
        let bankFactor = (side < 0) ? (1.0 + bankAngle * 0.24) : (1.0 - bankAngle * 0.24)
        let sx = side * clamped * max(0.18, bankFactor)
        let shearY = 0.28 * sin(flapAngle) - 0.07
        return (CGAffineTransform(a: sx, b: shearY, c: 0, d: 1.0, tx: 0, ty: 0), flapAngle)
    }

    private func drawButterfly(_ butterfly: ButterflyCompanion.Butterfly, scale: Double, in ctx: CGContext) {
        let palette = ButterflyPalette.palette(for: butterfly.species)
        let span = butterfly.wingSpan * scale
        let alt = min(1.0, max(0.0, butterfly.altitude))
        let shape = butterfly.species.wingShape
        let (forewing, hindwing) = makeWingPaths(shape: shape, span: span)

        // Feathery 2-layer wing-silhouette altitude shadow
        let shadowOffset = (3.0 + 13.0 * alt) * scale
        let baseShadowScale = 1.0 - 0.14 * alt
        let baseShadowAlpha = 0.22 - 0.08 * alt
        let shadowLayers: [(scaleMult: Double, alphaMult: Double)] = [
            (1.13, 0.38),
            (0.98, 0.72),
        ]
        for layer in shadowLayers {
            ctx.saveGState()
            ctx.translateBy(x: butterfly.position.x + shadowOffset * 0.55, y: butterfly.position.y + shadowOffset)
            ctx.rotate(by: butterfly.angle + .pi * 0.5)
            ctx.setFillColor(NSColor.black.withAlphaComponent(baseShadowAlpha * layer.alphaMult).cgColor)
            for side in [-1.0, 1.0] {
                let (hindTx, _) = wingTransform(side: side, openness: butterfly.hindWingOpenness, bankAngle: butterfly.bankAngle)
                let (foreTx, _) = wingTransform(side: side, openness: butterfly.wingOpenness, bankAngle: butterfly.bankAngle)

                ctx.saveGState()
                ctx.scaleBy(x: CGFloat(baseShadowScale * layer.scaleMult), y: CGFloat(baseShadowScale * layer.scaleMult))
                ctx.concatenate(hindTx)
                ctx.addPath(hindwing)
                ctx.fillPath()
                ctx.restoreGState()

                ctx.saveGState()
                ctx.scaleBy(x: CGFloat(baseShadowScale * layer.scaleMult), y: CGFloat(baseShadowScale * layer.scaleMult))
                ctx.concatenate(foreTx)
                ctx.addPath(forewing)
                ctx.fillPath()
                ctx.restoreGState()
            }
            ctx.restoreGState()
        }

        // Main 3D butterfly body + wings lifted by verticalBob
        ctx.saveGState()
        ctx.translateBy(x: butterfly.position.x, y: butterfly.position.y + butterfly.verticalBob)
        ctx.rotate(by: butterfly.angle + .pi * 0.5)

        let space = CGColorSpaceCreateDeviceRGB()

        for side in [-1.0, 1.0] {
            let wings: [(isForewing: Bool, path: CGMutablePath, openness: Double)] = [
                (false, hindwing, butterfly.hindWingOpenness),
                (true, forewing, butterfly.wingOpenness),
            ]
            for entry in wings {
                let isForewing = entry.isForewing
                let wing = entry.path
                let (wingTx, flapAngle) = wingTransform(side: side, openness: entry.openness, bankAngle: butterfly.bankAngle)
                let lightShade = 0.68 + 0.32 * cos(flapAngle)

                ctx.saveGState()
                ctx.concatenate(wingTx)

                ctx.saveGState()
                ctx.addPath(wing)
                ctx.clip()

                // Base gradient with 3D cosine lighting & morpho iridescence / glasswing transparency
                let innerCol = palette.secondary.withAlphaComponent(palette.membraneAlpha * lightShade)
                let outerCol: NSColor
                if butterfly.species == .morpho {
                    let irid = 0.50 + 0.50 * cos(flapAngle)
                    outerCol = NSColor(red: 0.06 * irid, green: 0.44 + 0.34 * irid, blue: 0.99, alpha: palette.membraneAlpha)
                } else {
                    outerCol = palette.primary.withAlphaComponent(palette.membraneAlpha * (0.78 + 0.22 * cos(flapAngle)))
                }
                if let grad = CGGradient(
                    colorsSpace: space,
                    colors: [innerCol.cgColor, outerCol.cgColor] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawRadialGradient(
                        grad,
                        startCenter: CGPoint(x: span * 0.08, y: isForewing ? -span * 0.06 : span * 0.10),
                        startRadius: 0,
                        endCenter: CGPoint(x: span * 0.45, y: isForewing ? -span * 0.22 : span * 0.22),
                        endRadius: span * 0.78,
                        options: [.drawsAfterEndLocation]
                    )
                }

                // Glasswing crystalline diagonal highlight & sub-apical cream slash
                if butterfly.species == .glasswing {
                    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.38 * lightShade).cgColor)
                    ctx.setLineWidth(CGFloat(4.0 * scale))
                    ctx.move(to: CGPoint(x: span * 0.14, y: isForewing ? -span * 0.18 : span * 0.08))
                    ctx.addLine(to: CGPoint(x: span * 0.64, y: isForewing ? -span * 0.44 : span * 0.28))
                    ctx.strokePath()
                    if isForewing {
                        ctx.setFillColor(palette.spot.cgColor)
                        ctx.fillEllipse(in: CGRect(x: span * 0.42, y: -span * 0.40, width: span * 0.26, height: span * 0.09))
                    }
                }

                // Anatomical discal cell & radiating branching venation
                ctx.setStrokeColor(palette.vein.cgColor)
                ctx.setLineWidth(CGFloat((butterfly.species == .monarch ? 1.35 : 0.85) * scale))
                ctx.setLineCap(.round)
                if isForewing {
                    let cellEnd = CGPoint(x: span * 0.38, y: -span * 0.24)
                    ctx.move(to: CGPoint(x: 0, y: -span * 0.10))
                    ctx.addQuadCurve(to: cellEnd, control: CGPoint(x: span * 0.18, y: -span * 0.26))
                    ctx.addQuadCurve(to: CGPoint(x: 0, y: -span * 0.02), control: CGPoint(x: span * 0.22, y: -span * 0.08))
                    let veinTips: [CGPoint] = [
                        CGPoint(x: span * 0.62, y: -span * 0.56),
                        CGPoint(x: span * 0.82, y: -span * 0.54),
                        CGPoint(x: span * 0.90, y: -span * 0.42),
                        CGPoint(x: span * 0.86, y: -span * 0.26),
                        CGPoint(x: span * 0.76, y: -span * 0.12),
                        CGPoint(x: span * 0.56, y: -span * 0.01),
                    ]
                    for tip in veinTips {
                        ctx.move(to: cellEnd)
                        ctx.addQuadCurve(to: tip, control: CGPoint(x: (cellEnd.x + tip.x) * 0.5, y: tip.y * 0.86))
                    }
                } else {
                    let cellEnd = CGPoint(x: span * 0.28, y: span * 0.19)
                    ctx.move(to: CGPoint(x: 0, y: span * 0.06))
                    ctx.addQuadCurve(to: cellEnd, control: CGPoint(x: span * 0.15, y: span * 0.09))
                    let veinTips: [CGPoint] = [
                        CGPoint(x: span * 0.58, y: span * 0.13),
                        CGPoint(x: span * 0.64, y: span * 0.28),
                        CGPoint(x: span * 0.52, y: span * 0.44),
                        CGPoint(x: span * 0.36, y: span * 0.49),
                        CGPoint(x: span * 0.18, y: span * 0.44),
                    ]
                    for tip in veinTips {
                        ctx.move(to: cellEnd)
                        ctx.addQuadCurve(to: tip, control: CGPoint(x: (cellEnd.x + tip.x) * 0.5, y: (cellEnd.y + tip.y) * 0.5))
                    }
                }
                ctx.strokePath()

                // Paint dark velvet margin ONLY along outer apical & trailing edges (never along x = 0 root!)
                let outerMargin = makeOuterMarginPath(shape: shape, isForewing: isForewing, span: span)
                if butterfly.species == .luna {
                    // Delicate pale creamy-gold trim along Luna trailing edges; maroon bar ONLY on forewing costal edge
                    ctx.setStrokeColor(NSColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 0.70).cgColor)
                    ctx.setLineWidth(CGFloat(0.055 * span))
                    ctx.setLineCap(.round)
                    ctx.addPath(outerMargin)
                    ctx.strokePath()
                } else {
                    let marginWidth = (shape == .delicate ? 0.09 : 0.16) * span
                    ctx.setStrokeColor(palette.border.cgColor)
                    ctx.setLineWidth(CGFloat(marginWidth))
                    ctx.setLineCap(.round)
                    ctx.setLineJoin(.round)
                    ctx.addPath(outerMargin)
                    ctx.strokePath()
                }

                // Species-authentic marginal spots, lunules, costal bars & eyespots
                drawSpeciesMarkings(butterfly.species, isForewing: isForewing, span: span, scale: scale, palette: palette, in: ctx)

                ctx.restoreGState()

                // Delicate hairline outline ONLY on outer edge for crisp Retina definition
                ctx.setStrokeColor(palette.border.withAlphaComponent(butterfly.species == .luna ? 0.32 : 0.72).cgColor)
                ctx.setLineWidth(CGFloat(0.85 * scale))
                ctx.addPath(outerMargin)
                ctx.strokePath()

                ctx.restoreGState()
            }
        }

        // 3-Segment Anatomical Body (Head, Velvety Thorax, Segmented Abdomen) + Antennae
        let bodyScale = span / 46.0
        ctx.setFillColor(palette.body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.7 * bodyScale, y: -span * 0.01, width: 3.4 * bodyScale, height: span * 0.35))
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(CGFloat(0.65 * bodyScale))
        for ring in 1...4 {
            let ry = span * (0.05 + Double(ring) * 0.06)
            ctx.move(to: CGPoint(x: -1.1 * bodyScale, y: ry))
            ctx.addLine(to: CGPoint(x: 1.1 * bodyScale, y: ry))
        }
        ctx.strokePath()

        // Thorax
        ctx.setFillColor(palette.body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -2.6 * bodyScale, y: -span * 0.18, width: 5.2 * bodyScale, height: span * 0.21))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.2 * bodyScale, y: -span * 0.15, width: 2.4 * bodyScale, height: span * 0.11))

        // Head + glistening compound eyes
        ctx.setFillColor(palette.body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.9 * bodyScale, y: -span * 0.24, width: 3.8 * bodyScale, height: 3.8 * bodyScale))
        if butterfly.perchTimer > 0 && butterfly.perchActivity == .sipping && butterfly.sippingPulse > 0.15 {
            let reach = (2.2 + 3.0 * butterfly.sippingPulse) * bodyScale
            ctx.setStrokeColor(palette.body.withAlphaComponent(0.78).cgColor)
            ctx.setLineWidth(CGFloat(0.55 * bodyScale))
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 0, y: -span * 0.24))
            ctx.addQuadCurve(
                to: CGPoint(x: 0, y: -span * 0.24 - reach),
                control: CGPoint(x: 0.9 * bodyScale, y: -span * 0.24 - reach * 0.55)
            )
            ctx.strokePath()
        }
        ctx.setFillColor(NSColor(red: 0.04, green: 0.04, blue: 0.07, alpha: 1).cgColor)
        for sign in [-1.0, 1.0] {
            ctx.fillEllipse(in: CGRect(x: sign * 1.45 * bodyScale - 0.85 * bodyScale, y: -span * 0.225,
                                       width: 1.7 * bodyScale, height: 1.7 * bodyScale))
        }

        // Clubbed antennae (or feathered antennae for Luna moth)
        ctx.setStrokeColor(palette.body.cgColor)
        ctx.setLineWidth(CGFloat(0.95 * bodyScale))
        ctx.setLineCap(.round)
        for sign in [-1.0, 1.0] {
            let start = CGPoint(x: sign * 0.7 * bodyScale, y: -span * 0.23)
            let ctrl = CGPoint(x: sign * 2.2 * bodyScale, y: -span * 0.36)
            let tip = CGPoint(x: sign * 5.8 * bodyScale, y: -span * 0.44)
            ctx.move(to: start)
            ctx.addQuadCurve(to: tip, control: ctrl)
            ctx.strokePath()

            if butterfly.species == .luna {
                // Delicate golden-tan feathered plumes along moth antennae
                ctx.setStrokeColor(palette.spot.withAlphaComponent(0.85).cgColor)
                ctx.setLineWidth(CGFloat(0.75 * bodyScale))
                for step in 1...4 {
                    let t = Double(step) / 5.0
                    let ax = (1 - t) * (1 - t) * start.x + 2 * (1 - t) * t * ctrl.x + t * t * tip.x
                    let ay = (1 - t) * (1 - t) * start.y + 2 * (1 - t) * t * ctrl.y + t * t * tip.y
                    ctx.move(to: CGPoint(x: ax, y: ay))
                    ctx.addLine(to: CGPoint(x: ax + sign * 2.2 * bodyScale, y: ay - 1.2 * bodyScale))
                }
                ctx.strokePath()
                ctx.setStrokeColor(palette.body.cgColor)
                ctx.setLineWidth(CGFloat(0.95 * bodyScale))
            } else {
                ctx.setFillColor(palette.body.cgColor)
                ctx.fillEllipse(in: CGRect(x: tip.x - 1.15 * bodyScale, y: tip.y - 1.15 * bodyScale,
                                           width: 2.3 * bodyScale, height: 2.3 * bodyScale))
            }
        }
        ctx.restoreGState()
    }

    private func drawSpeciesMarkings(
        _ species: ButterflyCompanion.Species,
        isForewing: Bool,
        span: Double,
        scale: Double,
        palette: ButterflyPalette,
        in ctx: CGContext
    ) {
        let dotScale = span / 46.0
        switch species {
        case .monarch:
            let spots: [CGPoint] = isForewing
                ? [
                    CGPoint(x: span * 0.86, y: -span * 0.49),
                    CGPoint(x: span * 0.89, y: -span * 0.39),
                    CGPoint(x: span * 0.85, y: -span * 0.28),
                    CGPoint(x: span * 0.79, y: -span * 0.18),
                    CGPoint(x: span * 0.70, y: -span * 0.08),
                    CGPoint(x: span * 0.78, y: -span * 0.45),
                    CGPoint(x: span * 0.79, y: -span * 0.33),
                ]
                : [
                    CGPoint(x: span * 0.62, y: span * 0.19),
                    CGPoint(x: span * 0.63, y: span * 0.29),
                    CGPoint(x: span * 0.55, y: span * 0.40),
                    CGPoint(x: span * 0.41, y: span * 0.46),
                    CGPoint(x: span * 0.25, y: span * 0.45),
                ]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in spots {
                let r = 1.45 * dotScale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .morpho:
            let pearls: [CGPoint] = isForewing
                ? [
                    CGPoint(x: span * 0.86, y: -span * 0.46),
                    CGPoint(x: span * 0.86, y: -span * 0.35),
                    CGPoint(x: span * 0.81, y: -span * 0.24),
                    CGPoint(x: span * 0.73, y: -span * 0.13),
                ]
                : [
                    CGPoint(x: span * 0.62, y: span * 0.22),
                    CGPoint(x: span * 0.60, y: span * 0.33),
                    CGPoint(x: span * 0.48, y: span * 0.43),
                ]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in pearls {
                let r = 1.35 * dotScale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .luna:
            // Plum-maroon costal bar strictly along the forewing leading edge
            if isForewing {
                ctx.setStrokeColor(palette.border.cgColor)
                ctx.setLineWidth(CGFloat(2.8 * dotScale))
                ctx.move(to: CGPoint(x: 0, y: -span * 0.15))
                ctx.addCurve(
                    to: CGPoint(x: span * 0.88, y: -span * 0.51),
                    control1: CGPoint(x: span * 0.30, y: -span * 0.64),
                    control2: CGPoint(x: span * 0.72, y: -span * 0.68)
                )
                ctx.strokePath()
            }
            let eyeCenter = isForewing ? CGPoint(x: span * 0.42, y: -span * 0.27) : CGPoint(x: span * 0.34, y: span * 0.24)
            let er = (isForewing ? 3.5 : 3.0) * dotScale
            ctx.setFillColor(palette.border.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er, y: eyeCenter.y - er, width: er * 2, height: er * 2))
            ctx.setFillColor(palette.spot.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er * 0.68, y: eyeCenter.y - er * 0.68, width: er * 1.36, height: er * 1.36))
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.88).cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er * 0.28, y: eyeCenter.y - er * 0.35, width: er * 0.52, height: er * 0.42))
        case .swallowtail:
            if !isForewing {
                let lunules: [CGPoint] = [
                    CGPoint(x: span * 0.58, y: span * 0.21),
                    CGPoint(x: span * 0.54, y: span * 0.33),
                    CGPoint(x: span * 0.38, y: span * 0.44),
                    CGPoint(x: span * 0.22, y: span * 0.44),
                ]
                ctx.setFillColor(palette.spot.cgColor)
                for pt in lunules {
                    ctx.fillEllipse(in: CGRect(x: pt.x - 1.9 * dotScale, y: pt.y - 1.4 * dotScale,
                                               width: 3.8 * dotScale, height: 2.8 * dotScale))
                }
            }
        case .amberwing:
            let dots: [CGPoint] = isForewing
                ? [CGPoint(x: span * 0.83, y: -span * 0.42), CGPoint(x: span * 0.80, y: -span * 0.28), CGPoint(x: span * 0.72, y: -span * 0.14)]
                : [CGPoint(x: span * 0.60, y: span * 0.23), CGPoint(x: span * 0.53, y: span * 0.37), CGPoint(x: span * 0.36, y: span * 0.44)]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in dots {
                let r = 1.45 * dotScale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .glasswing:
            break
        }
    }
}
