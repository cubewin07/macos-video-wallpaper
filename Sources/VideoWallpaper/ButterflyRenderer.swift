import AppKit
import CoreGraphics
import WallpaperCore

extension CompanionCanvasView {
    private struct ButterflyPalette {
        let primary: NSColor
        let secondary: NSColor
        let border: NSColor
        let spot: NSColor
        let alpha: Double

        static func palette(for species: ButterflyCompanion.Species) -> ButterflyPalette {
            switch species {
            case .morpho:
                return ButterflyPalette(
                    primary: NSColor(red: 0.14, green: 0.62, blue: 0.98, alpha: 1),
                    secondary: NSColor(red: 0.44, green: 0.88, blue: 1.0, alpha: 1),
                    border: NSColor(red: 0.08, green: 0.12, blue: 0.26, alpha: 0.92),
                    spot: NSColor(red: 0.90, green: 0.97, blue: 1.0, alpha: 0.9),
                    alpha: 0.92
                )
            case .monarch:
                return ButterflyPalette(
                    primary: NSColor(red: 0.98, green: 0.46, blue: 0.10, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.72, blue: 0.22, alpha: 1),
                    border: NSColor(red: 0.12, green: 0.09, blue: 0.08, alpha: 0.95),
                    spot: NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 0.95),
                    alpha: 0.94
                )
            case .luna:
                return ButterflyPalette(
                    primary: NSColor(red: 0.58, green: 0.94, blue: 0.72, alpha: 1),
                    secondary: NSColor(red: 0.86, green: 0.99, blue: 0.84, alpha: 1),
                    border: NSColor(red: 0.36, green: 0.64, blue: 0.48, alpha: 0.88),
                    spot: NSColor(red: 1.0, green: 0.86, blue: 0.48, alpha: 0.92),
                    alpha: 0.90
                )
            case .swallowtail:
                return ButterflyPalette(
                    primary: NSColor(red: 0.99, green: 0.62, blue: 0.78, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.90, blue: 0.94, alpha: 1),
                    border: NSColor(red: 0.42, green: 0.18, blue: 0.30, alpha: 0.88),
                    spot: NSColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 0.92),
                    alpha: 0.92
                )
            case .glasswing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.88, green: 0.94, blue: 1.0, alpha: 0.56),
                    secondary: NSColor(red: 1.0, green: 0.84, blue: 0.92, alpha: 0.44),
                    border: NSColor(red: 0.58, green: 0.34, blue: 0.32, alpha: 0.82),
                    spot: NSColor(red: 1.0, green: 0.98, blue: 0.96, alpha: 0.78),
                    alpha: 0.74
                )
            case .amberwing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.98, green: 0.72, blue: 0.18, alpha: 1),
                    secondary: NSColor(red: 0.90, green: 0.38, blue: 0.16, alpha: 1),
                    border: NSColor(red: 0.28, green: 0.14, blue: 0.08, alpha: 0.90),
                    spot: NSColor(red: 1.0, green: 0.95, blue: 0.74, alpha: 0.92),
                    alpha: 0.92
                )
            }
        }
    }

    func drawBlossoms(_ blossoms: [ButterflyCompanion.Blossom], scale: Double, in ctx: CGContext) {
        let petalTints: [NSColor] = [
            NSColor(red: 1.0, green: 0.74, blue: 0.86, alpha: 1),
            NSColor(red: 1.0, green: 0.88, blue: 0.58, alpha: 1),
            NSColor(red: 0.84, green: 0.76, blue: 1.0, alpha: 1),
            NSColor(red: 1.0, green: 0.78, blue: 0.68, alpha: 1),
        ]
        for blossom in blossoms {
            let bloomIn = smoothstep(0.0, 0.35, blossom.age)
            let fadeOut = blossom.age > 14.0 ? max(0, 1.0 - (blossom.age - 14.0) / 2.0) : 1.0
            let s = scale * bloomIn
            guard s > 0.02, fadeOut > 0.01 else { continue }

            let tint = petalTints[abs(blossom.tintIndex) % petalTints.count]
            ctx.saveGState()
            ctx.translateBy(x: blossom.position.x, y: blossom.position.y)
            ctx.rotate(by: blossom.rotation + blossom.age * 0.18)

            // Soft flower halo
            let haloRect = CGRect(x: -18 * s, y: -18 * s, width: 36 * s, height: 36 * s)
            ctx.setFillColor(tint.withAlphaComponent(0.16 * fadeOut).cgColor)
            ctx.fillEllipse(in: haloRect)

            let count = max(5, blossom.petalCount)
            for idx in 0..<count {
                let ang = Double(idx) / Double(count) * 2.0 * .pi
                ctx.saveGState()
                ctx.rotate(by: ang)
                let petal = CGMutablePath()
                petal.move(to: .zero)
                petal.addCurve(
                    to: CGPoint(x: 0, y: -15 * s),
                    control1: CGPoint(x: 8 * s, y: -4 * s),
                    control2: CGPoint(x: 6 * s, y: -14 * s)
                )
                petal.addCurve(
                    to: .zero,
                    control1: CGPoint(x: -6 * s, y: -14 * s),
                    control2: CGPoint(x: -8 * s, y: -4 * s)
                )
                petal.closeSubpath()
                ctx.setFillColor(tint.withAlphaComponent(0.86 * fadeOut).cgColor)
                ctx.addPath(petal)
                ctx.fillPath()
                ctx.restoreGState()
            }

            ctx.setFillColor(NSColor(red: 1.0, green: 0.90, blue: 0.40, alpha: 0.95 * fadeOut).cgColor)
            ctx.fillEllipse(in: CGRect(x: -4.2 * s, y: -4.2 * s, width: 8.4 * s, height: 8.4 * s))
            ctx.restoreGState()
        }
    }

    func drawButterflies(_ butterflies: [ButterflyCompanion.Butterfly], scale: Double, in ctx: CGContext) {
        for butterfly in butterflies {
            drawButterfly(butterfly, scale: scale, in: ctx)
        }
    }

    private func drawButterfly(_ butterfly: ButterflyCompanion.Butterfly, scale: Double, in ctx: CGContext) {
        let palette = ButterflyPalette.palette(for: butterfly.species)
        let span = butterfly.wingSpan * scale
        let openness = butterfly.wingOpenness
        let alt = min(1.0, max(0.0, butterfly.altitude))

        // Soft parallax shadow driven by butterfly altitude
        let shadowOffset = (3.0 + 13.0 * alt) * scale
        let shadowScale = 1.0 - 0.15 * alt
        let shadowAlpha = 0.24 - 0.08 * alt
        ctx.saveGState()
        ctx.translateBy(x: butterfly.position.x + shadowOffset * 0.6, y: butterfly.position.y + shadowOffset)
        ctx.rotate(by: butterfly.angle + .pi * 0.5)
        ctx.scaleBy(x: CGFloat(openness * shadowScale), y: CGFloat(shadowScale))
        ctx.setFillColor(NSColor.black.withAlphaComponent(shadowAlpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: -span * 0.65, y: -span * 0.45, width: span * 1.3, height: span * 0.9))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: butterfly.position.x, y: butterfly.position.y)
        ctx.rotate(by: butterfly.angle + .pi * 0.5)

        let space = CGColorSpaceCreateDeviceRGB()
        let shape = butterfly.species.wingShape

        // Left & right symmetric wings with 3D stroke & banking foreshortening
        for side in [-1.0, 1.0] {
            let bankFactor = (side < 0)
                ? (1.0 + butterfly.bankAngle * 0.24)
                : (1.0 - butterfly.bankAngle * 0.24)
            let wingScaleX = side * openness * max(0.18, bankFactor)
            ctx.saveGState()
            ctx.scaleBy(x: CGFloat(wingScaleX), y: 1.0)

            let forewing = CGMutablePath()
            forewing.move(to: CGPoint(x: 0, y: -span * 0.14))
            switch shape {
            case .classic:
                forewing.addCurve(
                    to: CGPoint(x: span * 0.86, y: -span * 0.48),
                    control1: CGPoint(x: span * 0.28, y: -span * 0.68),
                    control2: CGPoint(x: span * 0.72, y: -span * 0.70)
                )
                forewing.addCurve(
                    to: CGPoint(x: 0, y: span * 0.08),
                    control1: CGPoint(x: span * 0.90, y: -span * 0.12),
                    control2: CGPoint(x: span * 0.48, y: span * 0.14)
                )
            case .swallowtail:
                forewing.addCurve(
                    to: CGPoint(x: span * 0.92, y: -span * 0.54),
                    control1: CGPoint(x: span * 0.30, y: -span * 0.72),
                    control2: CGPoint(x: span * 0.78, y: -span * 0.74)
                )
                forewing.addCurve(
                    to: CGPoint(x: 0, y: span * 0.06),
                    control1: CGPoint(x: span * 0.88, y: -span * 0.14),
                    control2: CGPoint(x: span * 0.45, y: span * 0.12)
                )
            case .delicate:
                forewing.addCurve(
                    to: CGPoint(x: span * 0.84, y: -span * 0.38),
                    control1: CGPoint(x: span * 0.24, y: -span * 0.56),
                    control2: CGPoint(x: span * 0.68, y: -span * 0.58)
                )
                forewing.addCurve(
                    to: CGPoint(x: 0, y: span * 0.08),
                    control1: CGPoint(x: span * 0.84, y: -span * 0.06),
                    control2: CGPoint(x: span * 0.42, y: span * 0.12)
                )
            }
            forewing.closeSubpath()

            let hindwing = CGMutablePath()
            hindwing.move(to: CGPoint(x: 0, y: span * 0.02))
            switch shape {
            case .classic:
                hindwing.addCurve(
                    to: CGPoint(x: span * 0.64, y: span * 0.46),
                    control1: CGPoint(x: span * 0.58, y: span * 0.02),
                    control2: CGPoint(x: span * 0.76, y: span * 0.28)
                )
                hindwing.addCurve(
                    to: CGPoint(x: 0, y: span * 0.32),
                    control1: CGPoint(x: span * 0.42, y: span * 0.62),
                    control2: CGPoint(x: span * 0.14, y: span * 0.52)
                )
            case .swallowtail:
                hindwing.addCurve(
                    to: CGPoint(x: span * 0.62, y: span * 0.38),
                    control1: CGPoint(x: span * 0.55, y: 0),
                    control2: CGPoint(x: span * 0.72, y: span * 0.20)
                )
                // Graceful swallowtail streamer
                hindwing.addQuadCurve(
                    to: CGPoint(x: span * 0.42, y: span * 0.86),
                    control: CGPoint(x: span * 0.58, y: span * 0.64)
                )
                hindwing.addQuadCurve(
                    to: CGPoint(x: span * 0.28, y: span * 0.52),
                    control: CGPoint(x: span * 0.30, y: span * 0.72)
                )
                hindwing.addQuadCurve(
                    to: CGPoint(x: 0, y: span * 0.32),
                    control: CGPoint(x: span * 0.12, y: span * 0.48)
                )
            case .delicate:
                hindwing.addCurve(
                    to: CGPoint(x: span * 0.54, y: span * 0.38),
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

            for wing in [hindwing, forewing] {
                ctx.saveGState()
                ctx.addPath(wing)
                ctx.clip()
                if let grad = CGGradient(
                    colorsSpace: space,
                    colors: [
                        palette.secondary.withAlphaComponent(palette.alpha).cgColor,
                        palette.primary.withAlphaComponent(palette.alpha).cgColor,
                    ] as CFArray,
                    locations: [0, 1]
                ) {
                    ctx.drawLinearGradient(
                        grad,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: span * 0.85, y: -span * 0.35),
                        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                    )
                }
                ctx.restoreGState()

                ctx.setStrokeColor(palette.border.cgColor)
                ctx.setLineWidth(CGFloat((shape == .delicate ? 1.8 : 1.4) * scale))
                ctx.addPath(wing)
                ctx.strokePath()
            }

            // Delicate wing veins & bright edge accent spot
            ctx.setStrokeColor(palette.border.withAlphaComponent(0.55).cgColor)
            ctx.setLineWidth(CGFloat(0.9 * scale))
            ctx.move(to: CGPoint(x: 0, y: -span * 0.08))
            ctx.addQuadCurve(to: CGPoint(x: span * 0.65, y: -span * 0.42), control: CGPoint(x: span * 0.32, y: -span * 0.32))
            ctx.move(to: CGPoint(x: 0, y: span * 0.08))
            ctx.addQuadCurve(to: CGPoint(x: span * 0.45, y: span * 0.32), control: CGPoint(x: span * 0.24, y: span * 0.18))
            ctx.strokePath()

            ctx.setFillColor(palette.spot.cgColor)
            ctx.fillEllipse(in: CGRect(x: span * 0.56, y: -span * 0.46, width: 3.8 * scale, height: 3.8 * scale))
            ctx.fillEllipse(in: CGRect(x: span * 0.36, y: span * 0.24, width: 3.0 * scale, height: 3.0 * scale))

            ctx.restoreGState()
        }

        // Slender tapered body + antennae
        ctx.setFillColor(palette.border.cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.8 * scale, y: -span * 0.28, width: 3.6 * scale, height: span * 0.58))

        ctx.setStrokeColor(palette.border.cgColor)
        ctx.setLineWidth(CGFloat(1.0 * scale))
        ctx.setLineCap(.round)
        for sign in [-1.0, 1.0] {
            ctx.move(to: CGPoint(x: 0, y: -span * 0.26))
            ctx.addQuadCurve(to: CGPoint(x: sign * 5.0 * scale, y: -span * 0.48),
                             control: CGPoint(x: sign * 1.8 * scale, y: -span * 0.40))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}
