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
                        NSColor(red: 0.24, green: 0.92, blue: 0.68, alpha: 1),
                        NSColor(red: 0.08, green: 0.62, blue: 0.50, alpha: 1),
                        NSColor(red: 0.03, green: 0.34, blue: 0.30, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.84, green: 0.99, blue: 0.88, alpha: 0.92),
                    crestTint: NSColor(red: 0.52, green: 1.0, blue: 0.84, alpha: 0.88),
                    antlerGold: NSColor(red: 1.0, green: 0.88, blue: 0.44, alpha: 1),
                    auraColor: NSColor(red: 0.36, green: 0.96, blue: 0.74, alpha: 1),
                    trailColor: NSColor(red: 0.64, green: 1.0, blue: 0.86, alpha: 1),
                    pearlCore: NSColor(red: 0.94, green: 1.0, blue: 0.96, alpha: 1),
                    pearlHalo: NSColor(red: 0.38, green: 0.98, blue: 0.78, alpha: 0.85)
                )
            case .azure:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 0.34, green: 0.78, blue: 1.0, alpha: 1),
                        NSColor(red: 0.12, green: 0.44, blue: 0.92, alpha: 1),
                        NSColor(red: 0.06, green: 0.20, blue: 0.56, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.88, green: 0.97, blue: 1.0, alpha: 0.92),
                    crestTint: NSColor(red: 0.60, green: 0.93, blue: 1.0, alpha: 0.88),
                    antlerGold: NSColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1),
                    auraColor: NSColor(red: 0.36, green: 0.82, blue: 1.0, alpha: 1),
                    trailColor: NSColor(red: 0.62, green: 0.92, blue: 1.0, alpha: 1),
                    pearlCore: NSColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 1),
                    pearlHalo: NSColor(red: 0.40, green: 0.86, blue: 1.0, alpha: 0.85)
                )
            case .crimson:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 1.0, green: 0.46, blue: 0.22, alpha: 1),
                        NSColor(red: 0.84, green: 0.18, blue: 0.14, alpha: 1),
                        NSColor(red: 0.48, green: 0.06, blue: 0.08, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 1.0, green: 0.88, blue: 0.48, alpha: 0.94),
                    crestTint: NSColor(red: 1.0, green: 0.70, blue: 0.24, alpha: 0.88),
                    antlerGold: NSColor(red: 1.0, green: 0.86, blue: 0.32, alpha: 1),
                    auraColor: NSColor(red: 1.0, green: 0.54, blue: 0.22, alpha: 1),
                    trailColor: NSColor(red: 1.0, green: 0.76, blue: 0.38, alpha: 1),
                    pearlCore: NSColor(red: 1.0, green: 0.96, blue: 0.84, alpha: 1),
                    pearlHalo: NSColor(red: 1.0, green: 0.66, blue: 0.24, alpha: 0.86)
                )
            case .lunar:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 0.80, green: 0.74, blue: 1.0, alpha: 1),
                        NSColor(red: 0.46, green: 0.38, blue: 0.88, alpha: 1),
                        NSColor(red: 0.20, green: 0.16, blue: 0.52, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 0.95, green: 0.93, blue: 1.0, alpha: 0.94),
                    crestTint: NSColor(red: 0.86, green: 0.80, blue: 1.0, alpha: 0.88),
                    antlerGold: NSColor(red: 0.96, green: 0.95, blue: 1.0, alpha: 1),
                    auraColor: NSColor(red: 0.70, green: 0.58, blue: 1.0, alpha: 1),
                    trailColor: NSColor(red: 0.86, green: 0.80, blue: 1.0, alpha: 1),
                    pearlCore: NSColor(red: 0.98, green: 0.97, blue: 1.0, alpha: 1),
                    pearlHalo: NSColor(red: 0.74, green: 0.62, blue: 1.0, alpha: 0.86)
                )
            case .sakura:
                return DragonPalette(
                    bodyStops: [
                        NSColor(red: 1.0, green: 0.68, blue: 0.82, alpha: 1),
                        NSColor(red: 0.90, green: 0.42, blue: 0.64, alpha: 1),
                        NSColor(red: 0.58, green: 0.20, blue: 0.42, alpha: 1),
                    ],
                    bellyAccent: NSColor(red: 1.0, green: 0.96, blue: 0.98, alpha: 0.94),
                    crestTint: NSColor(red: 1.0, green: 0.86, blue: 0.93, alpha: 0.88),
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

            for k in 0..<2 {
                let ang = pearl.age * 4.2 + pearl.orbitPhase + Double(k) * .pi
                let sp = CGPoint(x: center.x + cos(ang) * 13 * scale, y: center.y + sin(ang) * 13 * scale)
                drawStar(at: sp, size: 5.5 * scale, color: palette.antlerGold.withAlphaComponent(0.85 * fade), in: ctx)
            }
        }
    }

    func drawDragon(_ dragon: DragonCompanion, scale: Double, in ctx: CGContext) {
        let palette = DragonPalette.palette(for: dragon.element)
        drawDragonTrail(dragon.trail + (dragon.spine.last.map { [.init(position: $0, velocity: .zero)] } ?? []), palette: palette, scale: scale, in: ctx)

        let spine = dragon.spine
        guard spine.count >= DragonCompanion.segmentCount else { return }

        let widthProfile: [Double] = [
            0.52, 0.68, 0.84, 0.96, 1.00, 0.99, 0.96, 0.91, 0.86, 0.80,
            0.74, 0.67, 0.60, 0.52, 0.44, 0.36, 0.29, 0.22, 0.15, 0.09,
        ]
        let maxHalf = 13.5 * scale

        var leftPts: [CGPoint] = []
        var rightPts: [CGPoint] = []
        var tangents: [CGPoint] = []
        leftPts.reserveCapacity(spine.count)
        rightPts.reserveCapacity(spine.count)
        tangents.reserveCapacity(spine.count)

        for i in spine.indices {
            let cur = spine[i]
            let prev = i > 0 ? spine[i - 1] : cur
            let next = i + 1 < spine.count ? spine[i + 1] : cur
            let tx = (i == 0) ? cos(dragon.angle) : (i == spine.count - 1 ? prev.x - cur.x : prev.x - next.x)
            let ty = (i == 0) ? sin(dragon.angle) : (i == spine.count - 1 ? prev.y - cur.y : prev.y - next.y)
            let len = max(0.001, hypot(tx, ty))
            let ux = tx / len
            let uy = ty / len
            let nx = -uy
            let ny = ux
            let w = widthProfile[min(i, widthProfile.count - 1)] * maxHalf
            leftPts.append(CGPoint(x: cur.x + nx * w, y: cur.y + ny * w))
            rightPts.append(CGPoint(x: cur.x - nx * w, y: cur.y - ny * w))
            tangents.append(CGPoint(x: ux, y: uy))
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
        ctx.setFillColor(NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 0.28).cgColor)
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
                                   endCenter: spine[1], endRadius: 70 * scale, options: [])
        }

        // Sculpted clawed dragon legs with elbow cloud-tufts at joints 5 and 13
        let turnLean = min(0.32, max(-0.32, dragon.angularVelocity * 0.16))
        drawDragonLimbs(at: spine, index: 5, span: 21 * scale, wave: dragon.wavePhase, turnLean: turnLean, palette: palette, in: ctx)
        drawDragonLimbs(at: spine, index: 13, span: 18 * scale, wave: dragon.wavePhase + 1.6, turnLean: turnLean * 0.65, palette: palette, in: ctx)

        // 3-layered flowing flame/silk tail plume
        drawDragonTailPlume(tailTip: spine[spine.count - 1], tailPre: spine[spine.count - 2],
                            wavePhase: dragon.wavePhase, scale: scale, palette: palette, in: ctx)

        // Main 3D sculpted serpentine body with rim shading & overlapping imbricated scales
        let tailTip = spine[spine.count - 1]
        ctx.saveGState()
        ctx.addPath(bodyPath)
        ctx.clip()
        if let bodyGrad = CGGradient(
            colorsSpace: space,
            colors: palette.bodyStops.map(\.cgColor) as CFArray,
            locations: [0, 0.52, 1]
        ) {
            ctx.drawLinearGradient(
                bodyGrad,
                start: spine[0],
                end: tailTip,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        // Cross-sectional 3D rim darkening along outer body contours
        ctx.setStrokeColor(palette.bodyStops[2].withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(CGFloat(7.5 * scale))
        ctx.addPath(bodyPath)
        ctx.strokePath()

        // Central dorsal cylindrical highlight sheen
        ctx.setLineCap(.round)
        for j in 1..<spine.count {
            let w = widthProfile[j] * maxHalf * 0.72
            ctx.setStrokeColor(palette.bellyAccent.withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(CGFloat(w))
            ctx.move(to: spine[j - 1])
            ctx.addLine(to: spine[j])
            ctx.strokePath()
        }

        // Overlapping imbricated scale crescents along joints 1..<18
        for j in 1..<(spine.count - 2) {
            let p = spine[j]
            let t = tangents[j]
            let segAngle = atan2(t.y, t.x)
            let r = widthProfile[j] * maxHalf * 0.88
            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: segAngle)

            // Dark scale under-shadow chevron
            ctx.setStrokeColor(palette.bodyStops[2].withAlphaComponent(0.52).cgColor)
            ctx.setLineWidth(CGFloat(1.7 * scale))
            ctx.move(to: CGPoint(x: -r * 0.25, y: -r * 0.72))
            ctx.addQuadCurve(to: CGPoint(x: -r * 0.25, y: r * 0.72), control: CGPoint(x: r * 0.48, y: 0))
            ctx.strokePath()

            // Specular scale rim highlight
            ctx.setStrokeColor(palette.bellyAccent.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(CGFloat(1.0 * scale))
            ctx.move(to: CGPoint(x: -r * 0.16, y: -r * 0.62))
            ctx.addQuadCurve(to: CGPoint(x: -r * 0.16, y: r * 0.62), control: CGPoint(x: r * 0.56, y: 0))
            ctx.strokePath()
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // Crisp subtle body outline
        ctx.setStrokeColor(palette.bodyStops[2].withAlphaComponent(0.65).cgColor)
        ctx.setLineWidth(CGFloat(1.1 * scale))
        ctx.addPath(bodyPath)
        ctx.strokePath()

        // Flowing scalloped dorsal fin crest along spine
        drawDorsalCrest(spine: spine, tangents: tangents, widthProfile: widthProfile,
                        wavePhase: dragon.wavePhase, maxHalf: maxHalf, scale: scale, palette: palette, in: ctx)

        // Sculpted Noble Eastern Dragon Head
        drawDragonHead(dragon, palette: palette, scale: scale, in: ctx)
    }

    private func drawDragonTrail(_ trail: [DragonCompanion.TrailMote], palette: DragonPalette, scale: Double, in ctx: CGContext) {
        guard trail.count >= 2 else { return }
        let space = CGColorSpaceCreateDeviceRGB()

        // Soft swirling mist puffs along wake
        for (i, mote) in trail.enumerated() where i % 2 == 0 {
            let life = max(0, 1.0 - mote.age / max(0.01, mote.duration))
            let t = Double(i) / Double(trail.count - 1)
            let alpha = life * life * t * 0.22
            guard alpha > 0.01 else { continue }
            let puffR = (9.0 + 13.0 * (1.0 - life)) * scale
            if let mistGrad = CGGradient(
                colorsSpace: space,
                colors: [
                    palette.trailColor.withAlphaComponent(alpha).cgColor,
                    palette.trailColor.withAlphaComponent(0).cgColor,
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(mistGrad, startCenter: mote.position, startRadius: 0,
                                       endCenter: mote.position, endRadius: puffR, options: [])
            }
        }

        // Luminous inner starlight ribbon core
        let points = trail.map(\.position)
        ctx.saveGState()
        ctx.setLineCap(.butt)
        ctx.setLineJoin(.round)
        for i in 1..<trail.count {
            let b = trail[i]
            let life = max(0, 1.0 - b.age / max(0.01, b.duration))
            let t = Double(i) / Double(trail.count - 1)
            let alpha = life * life * t * 0.42
            guard alpha > 0.01 else { continue }
            ctx.setStrokeColor(palette.trailColor.withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(CGFloat((1.8 + 5.0 * t) * life * scale))
            strokeTrail(points, at: i, in: ctx)

            if i % 5 == 0 && life > 0.4 {
                drawStar(at: b.position, size: 4.5 * life * scale,
                         color: palette.antlerGold.withAlphaComponent(alpha * 0.85), in: ctx)
            }
        }
        ctx.restoreGState()
    }

    private func drawDorsalCrest(
        spine: [CGPoint],
        tangents: [CGPoint],
        widthProfile: [Double],
        wavePhase: Double,
        maxHalf: Double,
        scale: Double,
        palette: DragonPalette,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        // Rippling translucent scalloped dorsal fin spines
        for j in 2..<(spine.count - 2) {
            let cur = spine[j]
            let next = spine[j + 1]
            let t = tangents[j]
            let nx = -t.y
            let ny = t.x
            let frac = Double(j) / Double(spine.count - 1)
            let sway = sin(wavePhase - frac * 5.0) * 3.8 * scale
            let finH = (11.5 - 6.5 * frac) * scale
            let baseMid = CGPoint(x: (cur.x + next.x) * 0.5, y: (cur.y + next.y) * 0.5)
            let tip = CGPoint(
                x: baseMid.x - t.x * finH * 0.72 + nx * sway,
                y: baseMid.y - t.y * finH * 0.72 + ny * sway
            )
            let spineFin = CGMutablePath()
            spineFin.move(to: CGPoint(x: cur.x + nx * 1.4 * scale, y: cur.y + ny * 1.4 * scale))
            spineFin.addQuadCurve(to: tip, control: CGPoint(x: cur.x + nx * sway * 0.6, y: cur.y + ny * sway * 0.6))
            spineFin.addQuadCurve(
                to: CGPoint(x: next.x - nx * 1.4 * scale, y: next.y - ny * 1.4 * scale),
                control: CGPoint(x: next.x - t.x * finH * 0.35 + nx * sway * 0.5, y: next.y - t.y * finH * 0.35 + ny * sway * 0.5)
            )
            spineFin.closeSubpath()
            ctx.setFillColor(palette.crestTint.withAlphaComponent(0.72).cgColor)
            ctx.addPath(spineFin)
            ctx.fillPath()
        }

        // Crisp glowing ridge line
        ctx.setStrokeColor(palette.bellyAccent.withAlphaComponent(0.60).cgColor)
        ctx.setLineWidth(CGFloat(1.6 * scale))
        ctx.setLineCap(.round)
        ctx.move(to: spine[1])
        for j in 2..<(spine.count - 1) { ctx.addLine(to: spine[j]) }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawDragonTailPlume(
        tailTip: CGPoint,
        tailPre: CGPoint,
        wavePhase: Double,
        scale: Double,
        palette: DragonPalette,
        in ctx: CGContext
    ) {
        let tailDir = atan2(tailTip.y - tailPre.y, tailTip.x - tailPre.x)
        let sway = sin(wavePhase - 4.5) * 0.22
        let wisps: [(angleOffset: Double, length: Double, width: Double, color: NSColor)] = [
            (0.28 + sway, 26 * scale, 5.2 * scale, palette.crestTint.withAlphaComponent(0.78)),
            (-0.28 + sway, 25 * scale, 5.0 * scale, palette.crestTint.withAlphaComponent(0.78)),
            (sway * 0.6, 33 * scale, 6.2 * scale, palette.antlerGold.withAlphaComponent(0.72)),
        ]
        for wisp in wisps {
            let ang = tailDir + wisp.angleOffset
            let perp = ang + .pi * 0.5
            let tip = CGPoint(x: tailTip.x + cos(ang) * wisp.length, y: tailTip.y + sin(ang) * wisp.length)
            let midL = CGPoint(
                x: tailTip.x + cos(ang) * wisp.length * 0.45 + cos(perp) * wisp.width,
                y: tailTip.y + sin(ang) * wisp.length * 0.45 + sin(perp) * wisp.width
            )
            let midR = CGPoint(
                x: tailTip.x + cos(ang) * wisp.length * 0.45 - cos(perp) * wisp.width,
                y: tailTip.y + sin(ang) * wisp.length * 0.45 - sin(perp) * wisp.width
            )
            let path = CGMutablePath()
            path.move(to: tailTip)
            path.addQuadCurve(to: tip, control: midL)
            path.addQuadCurve(to: tailTip, control: midR)
            path.closeSubpath()
            ctx.setFillColor(wisp.color.cgColor)
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    private func drawDragonLimbs(
        at spine: [CGPoint],
        index: Int,
        span: Double,
        wave: Double,
        turnLean: Double,
        palette: DragonPalette,
        in ctx: CGContext
    ) {
        guard index > 0 && index < spine.count else { return }
        let p = spine[index]
        let fwd = atan2(spine[index - 1].y - p.y, spine[index - 1].x - p.x)
        let row = sin(wave) * 0.16

        for sign in [-1.0, 1.0] {
            // 1. Muscular upper thigh/shoulder + bent forearm tucked backward
            let shoulderAng = fwd + sign * (2.15 + row) - turnLean
            let elbow = CGPoint(x: p.x + cos(shoulderAng) * span * 0.58, y: p.y + sin(shoulderAng) * span * 0.58)
            let forearmAng = fwd + sign * (2.68 + row * 0.7) - turnLean
            let paw = CGPoint(x: elbow.x + cos(forearmAng) * span * 0.56, y: elbow.y + sin(forearmAng) * span * 0.56)

            // Trailing flame/cloud wisp streaming from elbow
            let wispAng = fwd + .pi + sign * 0.25 - turnLean * 0.5
            let wispTip = CGPoint(x: elbow.x + cos(wispAng) * span * 0.95, y: elbow.y + sin(wispAng) * span * 0.95)
            let wispPath = CGMutablePath()
            wispPath.move(to: elbow)
            wispPath.addQuadCurve(
                to: wispTip,
                control: CGPoint(x: elbow.x + cos(wispAng + sign * 0.35) * span * 0.55,
                                 y: elbow.y + sin(wispAng + sign * 0.35) * span * 0.55)
            )
            wispPath.addQuadCurve(
                to: elbow,
                control: CGPoint(x: elbow.x + cos(wispAng - sign * 0.2) * span * 0.45,
                                 y: elbow.y + sin(wispAng - sign * 0.2) * span * 0.45)
            )
            wispPath.closeSubpath()
            ctx.setFillColor(palette.crestTint.withAlphaComponent(0.75).cgColor)
            ctx.addPath(wispPath)
            ctx.fillPath()

            // Limb strokes (upper thigh + forearm)
            ctx.setStrokeColor(palette.bodyStops[1].cgColor)
            ctx.setLineWidth(span * 0.26)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: p)
            ctx.addLine(to: elbow)
            ctx.addLine(to: paw)
            ctx.strokePath()

            ctx.setStrokeColor(palette.bodyStops[0].cgColor)
            ctx.setLineWidth(span * 0.14)
            ctx.move(to: p)
            ctx.addLine(to: elbow)
            ctx.addLine(to: paw)
            ctx.strokePath()

            // 3 curved pearlescent/gold talons at the paw
            ctx.setStrokeColor(palette.antlerGold.cgColor)
            ctx.setLineWidth(span * 0.085)
            for clawOffset in [-0.36, 0.0, 0.36] {
                let cAng = forearmAng + clawOffset
                let cTip = CGPoint(x: paw.x + cos(cAng) * span * 0.28, y: paw.y + sin(cAng) * span * 0.28)
                ctx.move(to: paw)
                ctx.addQuadCurve(
                    to: cTip,
                    control: CGPoint(x: paw.x + cos(cAng - sign * 0.2) * span * 0.16,
                                     y: paw.y + sin(cAng - sign * 0.2) * span * 0.16)
                )
            }
            ctx.strokePath()
        }
    }

    private func drawDragonHead(_ dragon: DragonCompanion, palette: DragonPalette, scale: Double, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: dragon.position.x, y: dragon.position.y)
        ctx.rotate(by: dragon.angle)
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let maneTrail = min(7.5, max(-7.5, -dragon.angularVelocity * 3.8))

        // 1. Multi-layered flowing flame/silk mane locks behind cheeks and jaw
        let maneLocks: [(yBase: Double, xTip: Double, yTip: Double, width: Double, alpha: Double)] = [
            (-10.5, -27, -19 + maneTrail, 4.2, 0.85),
            (-7.0, -30, -9 + maneTrail * 0.9, 4.6, 0.92),
            (-2.5, -26, -2 + maneTrail * 0.7, 4.0, 0.88),
            (2.5, -26, 2 + maneTrail * 0.7, 4.0, 0.88),
            (7.0, -30, 9 + maneTrail * 0.9, 4.6, 0.92),
            (10.5, -27, 19 + maneTrail, 4.2, 0.85),
        ]
        for lock in maneLocks {
            let lockPath = CGMutablePath()
            lockPath.move(to: CGPoint(x: -5, y: lock.yBase - lock.width * 0.5))
            lockPath.addQuadCurve(
                to: CGPoint(x: lock.xTip, y: lock.yTip),
                control: CGPoint(x: (lock.xTip - 5) * 0.5, y: lock.yTip - lock.width)
            )
            lockPath.addQuadCurve(
                to: CGPoint(x: -5, y: lock.yBase + lock.width * 0.5),
                control: CGPoint(x: (lock.xTip - 5) * 0.5, y: lock.yTip + lock.width * 0.85)
            )
            lockPath.closeSubpath()
            ctx.setFillColor(palette.crestTint.withAlphaComponent(lock.alpha).cgColor)
            ctx.addPath(lockPath)
            ctx.fillPath()
        }

        // 2. Sculpted tapered branching stag-like antlers (filled Bezier shapes, thick base -> pointed tines)
        for sign in [-1.0, 1.0] {
            let antler = CGMutablePath()
            antler.move(to: CGPoint(x: -1, y: sign * 5.0))
            antler.addCurve(
                to: CGPoint(x: -31, y: sign * 20),
                control1: CGPoint(x: -10, y: sign * 14),
                control2: CGPoint(x: -22, y: sign * 12)
            )
            // Back down main beam to first tine
            antler.addQuadCurve(
                to: CGPoint(x: -19, y: sign * 17),
                control: CGPoint(x: -24, y: sign * 16)
            )
            // Forked crown tine
            antler.addLine(to: CGPoint(x: -22, y: sign * 25))
            antler.addQuadCurve(
                to: CGPoint(x: -14, y: sign * 14),
                control: CGPoint(x: -17, y: sign * 19)
            )
            // Forward brow tine
            antler.addLine(to: CGPoint(x: -10, y: sign * 19))
            antler.addQuadCurve(
                to: CGPoint(x: -5, y: sign * 8.5),
                control: CGPoint(x: -8, y: sign * 12)
            )
            antler.closeSubpath()

            ctx.setFillColor(palette.antlerGold.cgColor)
            ctx.addPath(antler)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.42).cgColor)
            ctx.setLineWidth(0.8)
            ctx.addPath(antler)
            ctx.strokePath()
        }

        // 3. Sculpted 3D cranium, cheekbones & broad flaring snout
        let head = CGMutablePath()
        head.move(to: CGPoint(x: -10, y: -9.5))
        head.addCurve(to: CGPoint(x: 4, y: -11.5), control1: CGPoint(x: -5, y: -12), control2: CGPoint(x: 0, y: -12))
        head.addCurve(to: CGPoint(x: 18, y: -6.2), control1: CGPoint(x: 9, y: -9.5), control2: CGPoint(x: 13, y: -6.8))
        // Flaring nostril bridge & broad rounded snout tip
        head.addCurve(to: CGPoint(x: 26.5, y: 0), control1: CGPoint(x: 23, y: -7.5), control2: CGPoint(x: 27, y: -4.2))
        head.addCurve(to: CGPoint(x: 18, y: 6.2), control1: CGPoint(x: 27, y: 4.2), control2: CGPoint(x: 23, y: 7.5))
        head.addCurve(to: CGPoint(x: 4, y: 11.5), control1: CGPoint(x: 13, y: 6.8), control2: CGPoint(x: 9, y: 9.5))
        head.addCurve(to: CGPoint(x: -10, y: 9.5), control1: CGPoint(x: 0, y: 12), control2: CGPoint(x: -5, y: 12))
        head.closeSubpath()

        let space = CGColorSpaceCreateDeviceRGB()
        ctx.saveGState()
        ctx.addPath(head)
        ctx.clip()
        if let headGrad = CGGradient(
            colorsSpace: space,
            colors: [
                palette.bodyStops[0].cgColor,
                palette.bodyStops[1].cgColor,
                palette.bodyStops[2].cgColor,
            ] as CFArray,
            locations: [0, 0.6, 1]
        ) {
            ctx.drawRadialGradient(
                headGrad,
                startCenter: CGPoint(x: 8, y: 0),
                startRadius: 2,
                endCenter: CGPoint(x: 8, y: 0),
                endRadius: 22,
                options: [.drawsAfterEndLocation]
            )
        }
        // Luminous dorsal snout ridge plates
        ctx.setFillColor(palette.bellyAccent.withAlphaComponent(0.38).cgColor)
        ctx.fillEllipse(in: CGRect(x: 2, y: -3.0, width: 17, height: 6.0))
        ctx.restoreGState()

        ctx.setStrokeColor(palette.bodyStops[2].withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(head)
        ctx.strokePath()

        // Delicate dark nostril slits
        ctx.setFillColor(palette.bodyStops[2].cgColor)
        for sign in [-1.0, 1.0] {
            ctx.fillEllipse(in: CGRect(x: 21.0, y: sign * 3.2 - 1.1, width: 2.6, height: 1.8))
        }

        // 4. Tapered silky whiskers streaming back in S-curves trailing turn inertia
        let whiskerWave = sin(dragon.wavePhase * 1.4) * 5.0
        let turnSweep = min(10.0, max(-10.0, -dragon.angularVelocity * 5.2))
        ctx.setLineCap(.round)
        for sign in [-1.0, 1.0] {
            let start = CGPoint(x: 19, y: sign * 5.0)
            let mid = CGPoint(x: 1, y: sign * 14.5 + turnSweep * 0.5)
            let end = CGPoint(x: -22, y: sign * 20.5 + whiskerWave * sign + turnSweep)

            ctx.setStrokeColor(palette.antlerGold.withAlphaComponent(0.88).cgColor)
            ctx.setLineWidth(2.1)
            ctx.move(to: start)
            ctx.addQuadCurve(to: mid, control: CGPoint(x: 12, y: sign * 15 + turnSweep * 0.25))
            ctx.strokePath()

            ctx.setLineWidth(1.1)
            ctx.move(to: mid)
            ctx.addQuadCurve(to: end, control: CGPoint(x: -10, y: sign * 12 - whiskerWave * sign + turnSweep * 0.8))
            ctx.strokePath()
        }

        // 5. Fierce, noble eyes tucked beneath raised brow scales
        for sign in [-1.0, 1.0] {
            // Raised brow scale ridge
            ctx.setStrokeColor(palette.bodyStops[2].cgColor)
            ctx.setLineWidth(1.8)
            ctx.move(to: CGPoint(x: 0.5, y: sign * 7.5))
            ctx.addQuadCurve(to: CGPoint(x: 10.5, y: sign * 5.8), control: CGPoint(x: 5.5, y: sign * 8.6))
            ctx.strokePath()

            // Dark almond socket rim
            ctx.setFillColor(NSColor(red: 0.08, green: 0.06, blue: 0.10, alpha: 0.92).cgColor)
            ctx.fillEllipse(in: CGRect(x: 2.6, y: sign * 5.4 - 2.6, width: 6.6, height: 5.2))

            // Luminous elemental/gold iris
            ctx.setFillColor(palette.antlerGold.cgColor)
            ctx.fillEllipse(in: CGRect(x: 3.4, y: sign * 5.4 - 2.0, width: 5.0, height: 4.0))

            // Vertical dragon slit pupil + bright catchlight
            ctx.setFillColor(NSColor(red: 0.06, green: 0.04, blue: 0.08, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: 5.3, y: sign * 5.4 - 1.7, width: 1.4, height: 3.4))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: 4.5, y: sign * 5.4 - 1.3, width: 1.5, height: 1.5))
        }
        ctx.restoreGState()
    }
}
