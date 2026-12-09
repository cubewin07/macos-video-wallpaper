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

        static func palette(for species: ButterflyCompanion.Species) -> ButterflyPalette {
            switch species {
            case .morpho:
                return ButterflyPalette(
                    primary: NSColor(red: 0.10, green: 0.52, blue: 0.96, alpha: 1),
                    secondary: NSColor(red: 0.36, green: 0.86, blue: 1.0, alpha: 1),
                    border: NSColor(red: 0.06, green: 0.10, blue: 0.24, alpha: 0.94),
                    vein: NSColor(red: 0.07, green: 0.16, blue: 0.38, alpha: 0.48),
                    spot: NSColor(red: 0.86, green: 0.96, blue: 1.0, alpha: 0.94),
                    body: NSColor(red: 0.09, green: 0.12, blue: 0.22, alpha: 1),
                    alpha: 0.93
                )
            case .monarch:
                return ButterflyPalette(
                    primary: NSColor(red: 0.96, green: 0.42, blue: 0.08, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.70, blue: 0.18, alpha: 1),
                    border: NSColor(red: 0.10, green: 0.08, blue: 0.07, alpha: 0.96),
                    vein: NSColor(red: 0.10, green: 0.08, blue: 0.07, alpha: 0.88),
                    spot: NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 0.96),
                    body: NSColor(red: 0.12, green: 0.10, blue: 0.09, alpha: 1),
                    alpha: 0.95
                )
            case .luna:
                return ButterflyPalette(
                    primary: NSColor(red: 0.56, green: 0.92, blue: 0.68, alpha: 1),
                    secondary: NSColor(red: 0.86, green: 0.99, blue: 0.84, alpha: 1),
                    border: NSColor(red: 0.58, green: 0.26, blue: 0.42, alpha: 0.82),
                    vein: NSColor(red: 0.42, green: 0.74, blue: 0.52, alpha: 0.46),
                    spot: NSColor(red: 1.0, green: 0.82, blue: 0.36, alpha: 0.94),
                    body: NSColor(red: 0.94, green: 0.96, blue: 0.92, alpha: 1),
                    alpha: 0.91
                )
            case .swallowtail:
                return ButterflyPalette(
                    primary: NSColor(red: 0.99, green: 0.64, blue: 0.79, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.93, blue: 0.95, alpha: 1),
                    border: NSColor(red: 0.32, green: 0.12, blue: 0.24, alpha: 0.92),
                    vein: NSColor(red: 0.38, green: 0.16, blue: 0.28, alpha: 0.50),
                    spot: NSColor(red: 1.0, green: 0.42, blue: 0.58, alpha: 0.92),
                    body: NSColor(red: 0.24, green: 0.12, blue: 0.19, alpha: 1),
                    alpha: 0.93
                )
            case .glasswing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 0.28),
                    secondary: NSColor(red: 1.0, green: 0.88, blue: 0.94, alpha: 0.36),
                    border: NSColor(red: 0.46, green: 0.24, blue: 0.20, alpha: 0.90),
                    vein: NSColor(red: 0.46, green: 0.24, blue: 0.20, alpha: 0.68),
                    spot: NSColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 0.88),
                    body: NSColor(red: 0.28, green: 0.16, blue: 0.14, alpha: 1),
                    alpha: 0.82
                )
            case .amberwing:
                return ButterflyPalette(
                    primary: NSColor(red: 0.94, green: 0.48, blue: 0.14, alpha: 1),
                    secondary: NSColor(red: 1.0, green: 0.78, blue: 0.24, alpha: 1),
                    border: NSColor(red: 0.24, green: 0.11, blue: 0.06, alpha: 0.92),
                    vein: NSColor(red: 0.26, green: 0.12, blue: 0.07, alpha: 0.72),
                    spot: NSColor(red: 1.0, green: 0.95, blue: 0.76, alpha: 0.94),
                    body: NSColor(red: 0.22, green: 0.12, blue: 0.08, alpha: 1),
                    alpha: 0.93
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
            let s = scale * bloomIn
            guard s > 0.02, fadeOut > 0.01 else { continue }

            let pal = petalPalettes[abs(blossom.tintIndex) % petalPalettes.count]
            ctx.saveGState()
            ctx.translateBy(x: blossom.position.x, y: blossom.position.y)

            // Soft ground shadow beneath blossom
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.20 * fadeOut).cgColor)
            ctx.fillEllipse(in: CGRect(x: -14 * s, y: -11 * s, width: 28 * s, height: 28 * s))

            ctx.rotate(by: blossom.rotation + blossom.age * 0.18)

            // Soft flower ambient glow
            if let halo = CGGradient(
                colorsSpace: space,
                colors: [
                    pal.inner.withAlphaComponent(0.24 * fadeOut).cgColor,
                    pal.outer.withAlphaComponent(0).cgColor,
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(halo, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 22 * s, options: [])
            }

            let count = max(5, blossom.petalCount)
            for idx in 0..<count {
                let ang = Double(idx) / Double(count) * 2.0 * .pi
                ctx.saveGState()
                ctx.rotate(by: ang)

                // Sakura-notched botanical petal
                let petal = CGMutablePath()
                petal.move(to: .zero)
                petal.addCurve(
                    to: CGPoint(x: 1.8 * s, y: -15.5 * s),
                    control1: CGPoint(x: 8.5 * s, y: -4.5 * s),
                    control2: CGPoint(x: 6.5 * s, y: -14.5 * s)
                )
                petal.addLine(to: CGPoint(x: 0, y: -13.6 * s))
                petal.addLine(to: CGPoint(x: -1.8 * s, y: -15.5 * s))
                petal.addCurve(
                    to: .zero,
                    control1: CGPoint(x: -6.5 * s, y: -14.5 * s),
                    control2: CGPoint(x: -8.5 * s, y: -4.5 * s)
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
                    ctx.drawLinearGradient(pGrad, start: .zero, end: CGPoint(x: 0, y: -16 * s), options: [])
                }
                ctx.restoreGState()

                ctx.setStrokeColor(pal.inner.withAlphaComponent(0.28 * fadeOut).cgColor)
                ctx.setLineWidth(CGFloat(0.7 * s))
                ctx.addPath(petal)
                ctx.strokePath()
                ctx.restoreGState()
            }

            // Fine golden stamen filaments & pollen tips
            ctx.setStrokeColor(NSColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 0.85 * fadeOut).cgColor)
            ctx.setLineWidth(CGFloat(0.9 * s))
            for st in 0..<8 {
                let a = Double(st) * (.pi / 4.0) + 0.2
                let tip = CGPoint(x: cos(a) * 6.5 * s, y: sin(a) * 6.5 * s)
                ctx.move(to: .zero)
                ctx.addLine(to: tip)
                ctx.strokePath()
                ctx.setFillColor(NSColor(red: 1.0, green: 0.94, blue: 0.56, alpha: 0.92 * fadeOut).cgColor)
                ctx.fillEllipse(in: CGRect(x: tip.x - 1.1 * s, y: tip.y - 1.1 * s, width: 2.2 * s, height: 2.2 * s))
            }

            ctx.setFillColor(NSColor(red: 0.98, green: 0.78, blue: 0.24, alpha: 0.96 * fadeOut).cgColor)
            ctx.fillEllipse(in: CGRect(x: -3.2 * s, y: -3.2 * s, width: 6.4 * s, height: 6.4 * s))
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
        forewing.move(to: CGPoint(x: 0, y: -span * 0.16))
        switch shape {
        case .classic:
            forewing.addCurve(
                to: CGPoint(x: span * 0.90, y: -span * 0.52),
                control1: CGPoint(x: span * 0.30, y: -span * 0.68),
                control2: CGPoint(x: span * 0.74, y: -span * 0.74)
            )
            // Subtly scalloped outer forewing edge
            forewing.addCurve(
                to: CGPoint(x: span * 0.78, y: -span * 0.14),
                control1: CGPoint(x: span * 0.94, y: -span * 0.36),
                control2: CGPoint(x: span * 0.88, y: -span * 0.22)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.08),
                control1: CGPoint(x: span * 0.64, y: span * 0.04),
                control2: CGPoint(x: span * 0.34, y: span * 0.14)
            )
        case .swallowtail:
            forewing.addCurve(
                to: CGPoint(x: span * 0.95, y: -span * 0.58),
                control1: CGPoint(x: span * 0.32, y: -span * 0.70),
                control2: CGPoint(x: span * 0.78, y: -span * 0.78)
            )
            forewing.addCurve(
                to: CGPoint(x: span * 0.74, y: -span * 0.12),
                control1: CGPoint(x: span * 0.94, y: -span * 0.38),
                control2: CGPoint(x: span * 0.86, y: -span * 0.20)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.06),
                control1: CGPoint(x: span * 0.58, y: span * 0.04),
                control2: CGPoint(x: span * 0.32, y: span * 0.12)
            )
        case .delicate:
            forewing.addCurve(
                to: CGPoint(x: span * 0.88, y: -span * 0.42),
                control1: CGPoint(x: span * 0.26, y: -span * 0.56),
                control2: CGPoint(x: span * 0.72, y: -span * 0.62)
            )
            forewing.addCurve(
                to: CGPoint(x: 0, y: span * 0.08),
                control1: CGPoint(x: span * 0.88, y: -span * 0.06),
                control2: CGPoint(x: span * 0.42, y: span * 0.12)
            )
        }
        forewing.closeSubpath()

        let hindwing = CGMutablePath()
        hindwing.move(to: CGPoint(x: 0, y: span * 0.02))
        switch shape {
        case .classic:
            hindwing.addCurve(
                to: CGPoint(x: span * 0.68, y: span * 0.26),
                control1: CGPoint(x: span * 0.52, y: -span * 0.02),
                control2: CGPoint(x: span * 0.72, y: span * 0.10)
            )
            hindwing.addQuadCurve(
                to: CGPoint(x: span * 0.54, y: span * 0.46),
                control: CGPoint(x: span * 0.68, y: span * 0.38)
            )
            hindwing.addCurve(
                to: CGPoint(x: 0, y: span * 0.34),
                control1: CGPoint(x: span * 0.38, y: span * 0.60),
                control2: CGPoint(x: span * 0.14, y: span * 0.52)
            )
        case .swallowtail:
            hindwing.addCurve(
                to: CGPoint(x: span * 0.64, y: span * 0.34),
                control1: CGPoint(x: span * 0.52, y: -span * 0.02),
                control2: CGPoint(x: span * 0.72, y: span * 0.16)
            )
            // Flowing swallowtail streamer
            hindwing.addCurve(
                to: CGPoint(x: span * 0.44, y: span * 0.90),
                control1: CGPoint(x: span * 0.60, y: span * 0.56),
                control2: CGPoint(x: span * 0.56, y: span * 0.76)
            )
            hindwing.addCurve(
                to: CGPoint(x: span * 0.28, y: span * 0.52),
                control1: CGPoint(x: span * 0.36, y: span * 0.80),
                control2: CGPoint(x: span * 0.32, y: span * 0.64)
            )
            hindwing.addQuadCurve(
                to: CGPoint(x: 0, y: span * 0.34),
                control: CGPoint(x: span * 0.14, y: span * 0.50)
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

    private func drawButterfly(_ butterfly: ButterflyCompanion.Butterfly, scale: Double, in ctx: CGContext) {
        let palette = ButterflyPalette.palette(for: butterfly.species)
        let span = butterfly.wingSpan * scale
        let openness = butterfly.wingOpenness
        let alt = min(1.0, max(0.0, butterfly.altitude))
        let shape = butterfly.species.wingShape
        let (forewing, hindwing) = makeWingPaths(shape: shape, span: span)

        // Real wing-silhouette altitude shadow
        let shadowOffset = (3.0 + 13.0 * alt) * scale
        let shadowScale = 1.0 - 0.14 * alt
        let shadowAlpha = 0.22 - 0.08 * alt
        ctx.saveGState()
        ctx.translateBy(x: butterfly.position.x + shadowOffset * 0.6, y: butterfly.position.y + shadowOffset)
        ctx.rotate(by: butterfly.angle + .pi * 0.5)
        ctx.setFillColor(NSColor.black.withAlphaComponent(shadowAlpha).cgColor)
        for side in [-1.0, 1.0] {
            let bankFactor = (side < 0) ? (1.0 + butterfly.bankAngle * 0.24) : (1.0 - butterfly.bankAngle * 0.24)
            ctx.saveGState()
            ctx.scaleBy(x: CGFloat(side * openness * max(0.18, bankFactor) * shadowScale), y: CGFloat(shadowScale))
            ctx.addPath(hindwing)
            ctx.fillPath()
            ctx.addPath(forewing)
            ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: butterfly.position.x, y: butterfly.position.y)
        ctx.rotate(by: butterfly.angle + .pi * 0.5)

        let space = CGColorSpaceCreateDeviceRGB()
        let lightShade = 0.78 + 0.22 * openness

        // Left & right symmetric wings with 3D stroke, iridescence & species markings
        for side in [-1.0, 1.0] {
            let bankFactor = (side < 0)
                ? (1.0 + butterfly.bankAngle * 0.24)
                : (1.0 - butterfly.bankAngle * 0.24)
            let wingScaleX = side * openness * max(0.18, bankFactor)
            ctx.saveGState()
            ctx.scaleBy(x: CGFloat(wingScaleX), y: 1.0)

            for (wingIndex, wing) in [hindwing, forewing].enumerated() {
                let isForewing = (wingIndex == 1)
                ctx.saveGState()
                ctx.addPath(wing)
                ctx.clip()

                // Base gradient with subtle 3D wing lighting & morpho iridescence
                let innerCol = palette.secondary.withAlphaComponent(palette.alpha * lightShade)
                let outerCol: NSColor
                if butterfly.species == .morpho {
                    let irid = 0.55 + 0.45 * openness
                    outerCol = NSColor(red: 0.08 * irid, green: 0.46 + 0.28 * irid, blue: 0.98, alpha: palette.alpha)
                } else {
                    outerCol = palette.primary.withAlphaComponent(palette.alpha * (0.85 + 0.15 * openness))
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
                        endRadius: span * 0.75,
                        options: [.drawsAfterEndLocation]
                    )
                }

                // Species-specific inner highlights & clipped marginal border band
                if butterfly.species == .glasswing {
                    // Crystalline diagonal glass highlight + cream sub-apical band
                    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
                    ctx.setLineWidth(CGFloat(4.2 * scale))
                    ctx.move(to: CGPoint(x: span * 0.14, y: isForewing ? -span * 0.18 : span * 0.08))
                    ctx.addLine(to: CGPoint(x: span * 0.64, y: isForewing ? -span * 0.44 : span * 0.28))
                    ctx.strokePath()
                    if isForewing {
                        ctx.setFillColor(palette.spot.cgColor)
                        ctx.fillEllipse(in: CGRect(x: span * 0.42, y: -span * 0.40, width: span * 0.26, height: span * 0.10))
                    }
                }

                // Marginal border band clipped strictly inside wing perimeter
                let borderWidth = (shape == .delicate ? 0.11 : (butterfly.species == .luna ? 0.08 : 0.15)) * span
                ctx.setStrokeColor(palette.border.cgColor)
                ctx.setLineWidth(CGFloat(borderWidth))
                ctx.addPath(wing)
                ctx.strokePath()

                // Discal cell & multi-branching anatomical venation
                ctx.setStrokeColor(palette.vein.cgColor)
                ctx.setLineWidth(CGFloat((butterfly.species == .monarch ? 1.45 : 0.95) * scale))
                ctx.setLineCap(.round)
                if isForewing {
                    let cellEnd = CGPoint(x: span * 0.38, y: -span * 0.24)
                    ctx.move(to: CGPoint(x: 0, y: -span * 0.10))
                    ctx.addQuadCurve(to: cellEnd, control: CGPoint(x: span * 0.18, y: -span * 0.26))
                    ctx.addQuadCurve(to: CGPoint(x: 0, y: -span * 0.02), control: CGPoint(x: span * 0.22, y: -span * 0.08))
                    let veinTips: [CGPoint] = [
                        CGPoint(x: span * 0.72, y: -span * 0.56),
                        CGPoint(x: span * 0.88, y: -span * 0.44),
                        CGPoint(x: span * 0.84, y: -span * 0.24),
                        CGPoint(x: span * 0.68, y: -span * 0.06),
                    ]
                    for tip in veinTips {
                        ctx.move(to: cellEnd)
                        ctx.addQuadCurve(to: tip, control: CGPoint(x: (cellEnd.x + tip.x) * 0.5, y: tip.y * 0.85))
                    }
                } else {
                    let cellEnd = CGPoint(x: span * 0.28, y: span * 0.20)
                    ctx.move(to: CGPoint(x: 0, y: span * 0.06))
                    ctx.addQuadCurve(to: cellEnd, control: CGPoint(x: span * 0.15, y: span * 0.10))
                    let veinTips: [CGPoint] = [
                        CGPoint(x: span * 0.58, y: span * 0.16),
                        CGPoint(x: span * 0.62, y: span * 0.34),
                        CGPoint(x: span * 0.44, y: span * 0.48),
                        CGPoint(x: span * 0.22, y: span * 0.42),
                    ]
                    for tip in veinTips {
                        ctx.move(to: cellEnd)
                        ctx.addQuadCurve(to: tip, control: CGPoint(x: (cellEnd.x + tip.x) * 0.5, y: (cellEnd.y + tip.y) * 0.5))
                    }
                }
                ctx.strokePath()

                // Species signature markings (marginal pearls, lunules, eyespots)
                drawSpeciesMarkings(butterfly.species, isForewing: isForewing, span: span, scale: scale, palette: palette, in: ctx)

                ctx.restoreGState()

                // Crisp outer wing edge definition
                ctx.setStrokeColor(palette.border.withAlphaComponent(0.85).cgColor)
                ctx.setLineWidth(CGFloat(1.1 * scale))
                ctx.addPath(wing)
                ctx.strokePath()
            }

            ctx.restoreGState()
        }

        // 3-Segment Anatomical Body (Head, Thorax, Segmented Abdomen) + Clubbed Antennae
        ctx.setFillColor(palette.body.cgColor)
        // Tapered abdomen
        ctx.fillEllipse(in: CGRect(x: -1.6 * scale, y: -span * 0.02, width: 3.2 * scale, height: span * 0.34))
        // Subtle abdominal ring highlights
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(CGFloat(0.6 * scale))
        for ring in 1...3 {
            let ry = span * (0.06 + Double(ring) * 0.065)
            ctx.move(to: CGPoint(x: -1.1 * scale, y: ry))
            ctx.addLine(to: CGPoint(x: 1.1 * scale, y: ry))
        }
        ctx.strokePath()

        // Velvety thorax
        ctx.setFillColor(palette.body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -2.4 * scale, y: -span * 0.20, width: 4.8 * scale, height: span * 0.22))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.1 * scale, y: -span * 0.17, width: 2.2 * scale, height: span * 0.12))

        // Rounded head + compound eyes
        ctx.setFillColor(palette.body.cgColor)
        ctx.fillEllipse(in: CGRect(x: -1.8 * scale, y: -span * 0.28, width: 3.6 * scale, height: 3.6 * scale))
        ctx.setFillColor(NSColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1).cgColor)
        for sign in [-1.0, 1.0] {
            ctx.fillEllipse(in: CGRect(x: sign * 1.4 * scale - 0.8 * scale, y: -span * 0.26, width: 1.6 * scale, height: 1.6 * scale))
        }

        // Club-tipped sweeping antennae
        ctx.setStrokeColor(palette.body.cgColor)
        ctx.setLineWidth(CGFloat(0.95 * scale))
        ctx.setLineCap(.round)
        for sign in [-1.0, 1.0] {
            let tip = CGPoint(x: sign * 5.2 * scale, y: -span * 0.48)
            ctx.move(to: CGPoint(x: sign * 0.6 * scale, y: -span * 0.26))
            ctx.addQuadCurve(to: tip, control: CGPoint(x: sign * 1.8 * scale, y: -span * 0.40))
            ctx.strokePath()
            ctx.setFillColor(palette.body.cgColor)
            ctx.fillEllipse(in: CGRect(x: tip.x - 1.1 * scale, y: tip.y - 1.1 * scale, width: 2.2 * scale, height: 2.2 * scale))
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
        switch species {
        case .monarch:
            // Double row of crisp ivory sub-marginal spots along black border
            let spots: [CGPoint] = isForewing
                ? [
                    CGPoint(x: span * 0.84, y: -span * 0.50),
                    CGPoint(x: span * 0.88, y: -span * 0.40),
                    CGPoint(x: span * 0.84, y: -span * 0.29),
                    CGPoint(x: span * 0.78, y: -span * 0.19),
                    CGPoint(x: span * 0.68, y: -span * 0.09),
                    CGPoint(x: span * 0.74, y: -span * 0.46),
                    CGPoint(x: span * 0.76, y: -span * 0.34),
                ]
                : [
                    CGPoint(x: span * 0.62, y: span * 0.20),
                    CGPoint(x: span * 0.62, y: span * 0.30),
                    CGPoint(x: span * 0.54, y: span * 0.40),
                    CGPoint(x: span * 0.40, y: span * 0.46),
                    CGPoint(x: span * 0.25, y: span * 0.45),
                ]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in spots {
                let r = 1.6 * scale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .morpho:
            let pearls: [CGPoint] = isForewing
                ? [
                    CGPoint(x: span * 0.82, y: -span * 0.46),
                    CGPoint(x: span * 0.83, y: -span * 0.35),
                    CGPoint(x: span * 0.79, y: -span * 0.24),
                    CGPoint(x: span * 0.72, y: -span * 0.13),
                ]
                : [
                    CGPoint(x: span * 0.60, y: span * 0.23),
                    CGPoint(x: span * 0.58, y: span * 0.34),
                    CGPoint(x: span * 0.46, y: span * 0.43),
                ]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in pearls {
                let r = 1.45 * scale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .luna:
            // Rose-plum costal stripe on forewing + layered concentric eyespot
            if isForewing {
                ctx.setStrokeColor(palette.border.cgColor)
                ctx.setLineWidth(CGFloat(2.4 * scale))
                ctx.move(to: CGPoint(x: 0, y: -span * 0.15))
                ctx.addQuadCurve(to: CGPoint(x: span * 0.88, y: -span * 0.54), control: CGPoint(x: span * 0.42, y: -span * 0.52))
                ctx.strokePath()
            }
            let eyeCenter = isForewing ? CGPoint(x: span * 0.42, y: -span * 0.28) : CGPoint(x: span * 0.34, y: span * 0.24)
            let er = (isForewing ? 3.4 : 2.9) * scale
            ctx.setFillColor(palette.border.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er, y: eyeCenter.y - er, width: er * 2, height: er * 2))
            ctx.setFillColor(palette.spot.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er * 0.68, y: eyeCenter.y - er * 0.68, width: er * 1.36, height: er * 1.36))
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - er * 0.26, y: eyeCenter.y - er * 0.35, width: er * 0.52, height: er * 0.42))
        case .swallowtail:
            if !isForewing {
                // Rose-crimson marginal crescent lunules
                let lunules: [CGPoint] = [
                    CGPoint(x: span * 0.58, y: span * 0.22),
                    CGPoint(x: span * 0.54, y: span * 0.34),
                    CGPoint(x: span * 0.38, y: span * 0.44),
                    CGPoint(x: span * 0.22, y: span * 0.44),
                ]
                ctx.setFillColor(palette.spot.cgColor)
                for pt in lunules {
                    ctx.fillEllipse(in: CGRect(x: pt.x - 1.8 * scale, y: pt.y - 1.4 * scale, width: 3.6 * scale, height: 2.8 * scale))
                }
            }
        case .amberwing:
            let dots: [CGPoint] = isForewing
                ? [CGPoint(x: span * 0.80, y: -span * 0.42), CGPoint(x: span * 0.78, y: -span * 0.28), CGPoint(x: span * 0.70, y: -span * 0.14)]
                : [CGPoint(x: span * 0.58, y: span * 0.24), CGPoint(x: span * 0.52, y: span * 0.37), CGPoint(x: span * 0.36, y: span * 0.44)]
            ctx.setFillColor(palette.spot.cgColor)
            for pt in dots {
                let r = 1.5 * scale
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
        case .glasswing:
            break
        }
    }
}
