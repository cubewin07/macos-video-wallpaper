import AppKit
import CoreGraphics
import WallpaperCore

extension CompanionCanvasView {
    private struct JellyPalette {
        let haloColor: NSColor
        let outerBell: NSColor
        let midBell: NSColor
        let coreGlow: NSColor
        let rimAccent: NSColor
        let tentacleColor: NSColor

        static func palette(for species: JellyfishCompanion.Species) -> JellyPalette {
            switch species {
            case .moon:
                return JellyPalette(
                    haloColor: NSColor(red: 0.48, green: 0.88, blue: 1.0, alpha: 1),
                    outerBell: NSColor(red: 0.36, green: 0.78, blue: 0.98, alpha: 0.42),
                    midBell: NSColor(red: 0.65, green: 0.94, blue: 1.0, alpha: 0.66),
                    coreGlow: NSColor(red: 0.90, green: 0.99, blue: 1.0, alpha: 0.92),
                    rimAccent: NSColor(red: 0.72, green: 0.96, blue: 1.0, alpha: 0.85),
                    tentacleColor: NSColor(red: 0.62, green: 0.92, blue: 1.0, alpha: 0.58)
                )
            case .nettle:
                return JellyPalette(
                    haloColor: NSColor(red: 1.0, green: 0.56, blue: 0.34, alpha: 1),
                    outerBell: NSColor(red: 0.94, green: 0.38, blue: 0.24, alpha: 0.48),
                    midBell: NSColor(red: 1.0, green: 0.64, blue: 0.32, alpha: 0.72),
                    coreGlow: NSColor(red: 1.0, green: 0.90, blue: 0.66, alpha: 0.94),
                    rimAccent: NSColor(red: 1.0, green: 0.76, blue: 0.45, alpha: 0.88),
                    tentacleColor: NSColor(red: 1.0, green: 0.58, blue: 0.36, alpha: 0.62)
                )
            case .crystal:
                return JellyPalette(
                    haloColor: NSColor(red: 0.34, green: 0.98, blue: 0.76, alpha: 1),
                    outerBell: NSColor(red: 0.20, green: 0.84, blue: 0.68, alpha: 0.40),
                    midBell: NSColor(red: 0.48, green: 0.98, blue: 0.84, alpha: 0.66),
                    coreGlow: NSColor(red: 0.88, green: 1.0, blue: 0.95, alpha: 0.94),
                    rimAccent: NSColor(red: 0.56, green: 1.0, blue: 0.86, alpha: 0.88),
                    tentacleColor: NSColor(red: 0.45, green: 0.96, blue: 0.80, alpha: 0.58)
                )
            case .violet:
                return JellyPalette(
                    haloColor: NSColor(red: 0.78, green: 0.46, blue: 1.0, alpha: 1),
                    outerBell: NSColor(red: 0.62, green: 0.28, blue: 0.94, alpha: 0.46),
                    midBell: NSColor(red: 0.86, green: 0.52, blue: 1.0, alpha: 0.72),
                    coreGlow: NSColor(red: 0.98, green: 0.86, blue: 1.0, alpha: 0.94),
                    rimAccent: NSColor(red: 0.92, green: 0.66, blue: 1.0, alpha: 0.88),
                    tentacleColor: NSColor(red: 0.82, green: 0.52, blue: 1.0, alpha: 0.60)
                )
            case .golden:
                return JellyPalette(
                    haloColor: NSColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1),
                    outerBell: NSColor(red: 0.96, green: 0.68, blue: 0.16, alpha: 0.46),
                    midBell: NSColor(red: 1.0, green: 0.86, blue: 0.38, alpha: 0.72),
                    coreGlow: NSColor(red: 1.0, green: 0.97, blue: 0.78, alpha: 0.94),
                    rimAccent: NSColor(red: 1.0, green: 0.92, blue: 0.56, alpha: 0.88),
                    tentacleColor: NSColor(red: 1.0, green: 0.82, blue: 0.38, alpha: 0.60)
                )
            case .abyssal:
                return JellyPalette(
                    haloColor: NSColor(red: 0.36, green: 0.56, blue: 1.0, alpha: 1),
                    outerBell: NSColor(red: 0.18, green: 0.30, blue: 0.78, alpha: 0.52),
                    midBell: NSColor(red: 0.36, green: 0.58, blue: 0.98, alpha: 0.74),
                    coreGlow: NSColor(red: 0.76, green: 0.88, blue: 1.0, alpha: 0.94),
                    rimAccent: NSColor(red: 0.54, green: 0.76, blue: 1.0, alpha: 0.88),
                    tentacleColor: NSColor(red: 0.42, green: 0.64, blue: 1.0, alpha: 0.62)
                )
            }
        }
    }

    func drawPlankton(_ plankton: [JellyfishCompanion.Plankton], scale: Double, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        for item in plankton {
            let fade = item.age > 16.0 ? max(0, 1.0 - (item.age - 16.0) / 2.0) : 1.0
            let pulse = 0.88 + 0.12 * sin(item.age * 5.2)
            let p = item.position
            let r = 15 * scale * pulse

            if let grad = CGGradient(
                colorsSpace: space,
                colors: [
                    NSColor(red: 0.72, green: 0.98, blue: 1.0, alpha: 0.85 * fade).cgColor,
                    NSColor(red: 0.36, green: 0.86, blue: 1.0, alpha: 0.28 * fade).cgColor,
                    NSColor(red: 0.24, green: 0.70, blue: 1.0, alpha: 0).cgColor,
                ] as CFArray,
                locations: [0, 0.45, 1]
            ) {
                ctx.drawRadialGradient(grad, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
            }

            ctx.setFillColor(NSColor(red: 0.92, green: 1.0, blue: 1.0, alpha: fade).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 3.2 * scale, y: p.y - 3.2 * scale,
                                       width: 6.4 * scale, height: 6.4 * scale))
        }
    }

    func drawJellyfishSchool(_ jellies: [JellyfishCompanion.Jelly], scale: Double, in ctx: CGContext) {
        for jelly in jellies {
            drawJellyfish(jelly, scale: scale, in: ctx)
        }
    }

    private func drawJellyfish(_ jelly: JellyfishCompanion.Jelly, scale: Double, in ctx: CGContext) {
        let palette = JellyPalette.palette(for: jelly.species)
        let r = jelly.bellRadius * scale
        let pulse = sin(jelly.pulsePhase)
        let haloIntensity = 0.20 + 0.08 * max(0, pulse) + 0.22 * jelly.glowBoost

        // Ambient bioluminescent halo
        let space = CGColorSpaceCreateDeviceRGB()
        if let halo = CGGradient(
            colorsSpace: space,
            colors: [
                palette.haloColor.withAlphaComponent(haloIntensity).cgColor,
                palette.haloColor.withAlphaComponent(0).cgColor,
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(halo, startCenter: jelly.position, startRadius: 0,
                                   endCenter: jelly.position, endRadius: r * 2.15, options: [])
        }

        // Trailing articulated tentacles
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for (tIndex, tentacle) in jelly.tentacles.enumerated() where tentacle.count >= 2 {
            let path = CGMutablePath()
            path.move(to: tentacle[0])
            for j in 1..<tentacle.count {
                let prev = tentacle[j - 1]
                let cur = tentacle[j]
                let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
                path.addQuadCurve(to: mid, control: prev)
            }
            if let last = tentacle.last {
                path.addLine(to: last)
            }
            let isInner = tIndex == 1 || tIndex == 2
            ctx.setStrokeColor(palette.tentacleColor.withAlphaComponent(isInner ? 0.65 : 0.48).cgColor)
            ctx.setLineWidth(CGFloat((isInner ? 2.4 : 1.7) * scale))
            ctx.addPath(path)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Two central ruffled oral arms
        let backX = -cos(jelly.heading)
        let backY = -sin(jelly.heading)
        let perpX = -sin(jelly.heading)
        let perpY = cos(jelly.heading)
        for sign in [-1.0, 1.0] {
            let armLen = r * 1.45
            let sway = sin(jelly.pulsePhase * 1.2 + sign * 0.9) * r * 0.25
            let root = CGPoint(
                x: jelly.position.x + perpX * r * 0.16 * sign + backX * r * 0.15,
                y: jelly.position.y + perpY * r * 0.16 * sign + backY * r * 0.15
            )
            let mid = CGPoint(
                x: root.x + backX * armLen * 0.55 + perpX * (sway + sign * r * 0.12),
                y: root.y + backY * armLen * 0.55 + perpY * (sway + sign * r * 0.12)
            )
            let tip = CGPoint(
                x: root.x + backX * armLen + perpX * (-sway * 0.6 + sign * r * 0.08),
                y: root.y + backY * armLen + perpY * (-sway * 0.6 + sign * r * 0.08)
            )
            let arm = CGMutablePath()
            arm.move(to: root)
            arm.addQuadCurve(to: tip, control: mid)
            ctx.setStrokeColor(palette.coreGlow.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(CGFloat(3.4 * scale))
            ctx.setLineCap(.round)
            ctx.addPath(arm)
            ctx.strokePath()
        }

        // Sculpted domed bell oriented along heading
        ctx.saveGState()
        ctx.translateBy(x: jelly.position.x, y: jelly.position.y)
        ctx.rotate(by: jelly.heading + .pi * 0.5)
        let radialScale = 1.0 - 0.14 * pulse
        let axialScale = 1.0 + 0.12 * pulse
        ctx.scaleBy(x: CGFloat(radialScale), y: CGFloat(axialScale))

        let bell = CGMutablePath()
        bell.move(to: CGPoint(x: -r, y: r * 0.14))
        bell.addCurve(
            to: CGPoint(x: 0, y: -r * 0.92),
            control1: CGPoint(x: -r * 1.02, y: -r * 0.62),
            control2: CGPoint(x: -r * 0.52, y: -r * 0.92)
        )
        bell.addCurve(
            to: CGPoint(x: r, y: r * 0.14),
            control1: CGPoint(x: r * 0.52, y: -r * 0.92),
            control2: CGPoint(x: r * 1.02, y: -r * 0.62)
        )
        // Scalloped underside rim
        bell.addQuadCurve(to: CGPoint(x: r * 0.35, y: r * 0.24), control: CGPoint(x: r * 0.70, y: r * 0.05))
        bell.addQuadCurve(to: CGPoint(x: -r * 0.35, y: r * 0.24), control: CGPoint(x: 0, y: r * 0.10))
        bell.addQuadCurve(to: CGPoint(x: -r, y: r * 0.14), control: CGPoint(x: -r * 0.70, y: r * 0.05))
        bell.closeSubpath()

        ctx.saveGState()
        ctx.addPath(bell)
        ctx.clip()
        if let bellGrad = CGGradient(
            colorsSpace: space,
            colors: [
                palette.coreGlow.cgColor,
                palette.midBell.cgColor,
                palette.outerBell.cgColor,
            ] as CFArray,
            locations: [0, 0.52, 1]
        ) {
            ctx.drawRadialGradient(
                bellGrad,
                startCenter: CGPoint(x: 0, y: -r * 0.28),
                startRadius: 0,
                endCenter: CGPoint(x: 0, y: -r * 0.18),
                endRadius: r * 1.15,
                options: [.drawsAfterEndLocation]
            )
        }

        // Inner bioluminescent horseshoe / radial crown
        ctx.setStrokeColor(palette.coreGlow.withAlphaComponent(0.55 + 0.35 * jelly.glowBoost).cgColor)
        ctx.setLineWidth(CGFloat(1.6 * scale))
        for rib in [-0.48, -0.18, 0.18, 0.48] {
            ctx.move(to: CGPoint(x: 0, y: -r * 0.42))
            ctx.addQuadCurve(to: CGPoint(x: r * rib, y: r * 0.10),
                             control: CGPoint(x: r * rib * 0.65, y: -r * 0.20))
        }
        ctx.strokePath()

        // Glossy top crescent sheen
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.32).cgColor)
        ctx.fillEllipse(in: CGRect(x: -r * 0.45, y: -r * 0.74, width: r * 0.90, height: r * 0.28))
        ctx.restoreGState()

        // Rim highlight
        ctx.setStrokeColor(palette.rimAccent.withAlphaComponent(0.75 + 0.25 * jelly.glowBoost).cgColor)
        ctx.setLineWidth(CGFloat(1.5 * scale))
        ctx.addPath(bell)
        ctx.strokePath()
        ctx.restoreGState()
    }
}
