import AppKit
import CoreGraphics
import WallpaperCore

/// Transparent Retina desktop view drawing an interactive Spirit Fox or Koi Pond (#17).
@MainActor
final class CompanionCanvasView: NSView {
    enum Mode {
        case fox(FoxCompanion)
        case koi(KoiCompanion)
    }

    var mode: Mode
    var settings: InteractiveWallpaper {
        didSet {
            guard settings.style != oldValue.style, settings.style.isCompanion else { return }
            mode = Self.makeMode(for: settings.style, size: bounds.size)
            needsDisplay = true
        }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    init(frame: NSRect, settings: InteractiveWallpaper) {
        self.settings = settings
        self.mode = Self.makeMode(for: settings.style, size: frame.size)
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeMode(for style: InteractiveWallpaper.Style, size: CGSize) -> Mode {
        switch style {
        case .koi: .koi(KoiCompanion(bounds: size))
        case .fox, .ripple, .bloom, .sparks: .fox(FoxCompanion(bounds: size))
        }
    }

    func resizeSimulation(to size: CGSize) {
        switch mode {
        case .fox(var fox):
            fox.resize(to: size)
            mode = .fox(fox)
        case .koi(var koi):
            koi.resize(to: size)
            mode = .koi(koi)
        }
    }

    func handleClick(at localPoint: CGPoint) {
        switch mode {
        case .fox(var fox):
            fox.handleClick(at: localPoint, settings: settings)
            mode = .fox(fox)
        case .koi(var koi):
            koi.handleClick(at: localPoint, settings: settings)
            mode = .koi(koi)
        }
        needsDisplay = true
    }

    func step(dt: Double) {
        switch mode {
        case .fox(var fox):
            fox.step(dt: dt, settings: settings)
            mode = .fox(fox)
        case .koi(var koi):
            koi.step(dt: dt, settings: settings)
            mode = .koi(koi)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let scale = FoxCompanion.scaleFactor(for: settings.size)

        switch mode {
        case .fox(let fox):
            drawRipples(fox.ripples, in: ctx)
            drawLures(fox.lures, scale: scale, in: ctx)
            drawFox(fox, scale: scale, in: ctx)
            drawParticles(fox.particles, in: ctx)
        case .koi(let koi):
            drawRipples(koi.ripples, in: ctx)
            drawPellets(koi.pellets, scale: scale, in: ctx)
            drawKoiSchool(koi.fish, scale: scale, in: ctx)
            drawParticles(koi.particles, in: ctx)
        }
    }

    // MARK: - Spirit Fox

    private func drawFox(_ fox: FoxCompanion, scale: CGFloat, in ctx: CGContext) {
        // Ground contact shadow
        let shadowScale = max(0.35, 1.0 - fox.jumpHeight / (150.0 * scale))
        let shadowRect = CGRect(
            x: fox.position.x - 40 * scale * shadowScale,
            y: fox.position.y + 18 * scale,
            width: 80 * scale * shadowScale,
            height: 18 * scale * shadowScale
        )
        ctx.saveGState()
        ctx.setFillColor(NSColor(red: 0.04, green: 0.02, blue: 0.08, alpha: 0.34 * shadowScale).cgColor)
        ctx.fillEllipse(in: shadowRect)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: fox.position.x, y: fox.position.y - fox.jumpHeight)
        if abs(fox.flipAngle) > 0.001 {
            ctx.rotate(by: fox.flipAngle)
        }
        ctx.scaleBy(x: CGFloat(fox.facing * fox.squashX) * scale, y: CGFloat(fox.squashY) * scale)

        if fox.activity == .sleeping {
            drawSleepingFox(breathe: fox.breathePhase, tailPhase: fox.tailPhase, in: ctx)
        } else {
            drawAwakeFox(fox, scale: scale, in: ctx)
        }
        ctx.restoreGState()
    }

    private func drawSleepingFox(breathe: Double, tailPhase: Double, in ctx: CGContext) {
        let breath = 1.0 + 0.03 * sin(breathe)
        ctx.scaleBy(x: 1.0 + (1.0 - breath) * 0.4, y: breath)

        // Curled terracotta loaf body
        let bodyRect = CGRect(x: -36, y: -12, width: 72, height: 40)
        ctx.setFillColor(NSColor(red: 0.90, green: 0.43, blue: 0.17, alpha: 1).cgColor)
        ctx.fillEllipse(in: bodyRect)

        // Darker dorsal fur arc
        ctx.setFillColor(NSColor(red: 0.77, green: 0.31, blue: 0.11, alpha: 0.85).cgColor)
        ctx.fillEllipse(in: CGRect(x: -30, y: -11, width: 58, height: 22))

        // Curled fluffy tail wrapping around snout
        let tailSway = sin(tailPhase) * 2.5
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -24, y: 12))
        tail.addCurve(to: CGPoint(x: 16, y: 24 + tailSway),
                      control1: CGPoint(x: -44, y: 34),
                      control2: CGPoint(x: -6, y: 38 + tailSway))
        tail.addCurve(to: CGPoint(x: -14, y: 8),
                      control1: CGPoint(x: 24, y: 10),
                      control2: CGPoint(x: -6, y: 20))
        tail.closeSubpath()
        ctx.setFillColor(NSColor(red: 0.95, green: 0.50, blue: 0.22, alpha: 1).cgColor)
        ctx.addPath(tail)
        ctx.fillPath()

        // Cream tail tip tucked near nose
        ctx.setFillColor(NSColor(red: 1.0, green: 0.96, blue: 0.89, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 4, y: 10 + tailSway * 0.5, width: 18, height: 14))

        // Tucked head
        ctx.setFillColor(NSColor(red: 0.94, green: 0.48, blue: 0.21, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 4, y: -18, width: 34, height: 30))

        // Cream cheek mask
        ctx.setFillColor(NSColor(red: 1.0, green: 0.95, blue: 0.88, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 15, y: -4, width: 22, height: 15))

        // Dropped ears
        for (ox, oy) in [(CGFloat(6), CGFloat(-18)), (CGFloat(22), CGFloat(-17))] {
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: ox, y: oy + 6))
            ear.addQuadCurve(to: CGPoint(x: ox - 6, y: oy - 11), control: CGPoint(x: ox - 10, y: oy - 2))
            ear.addQuadCurve(to: CGPoint(x: ox + 9, y: oy + 3), control: CGPoint(x: ox + 4, y: oy - 6))
            ear.closeSubpath()
            ctx.setFillColor(NSColor(red: 0.86, green: 0.39, blue: 0.15, alpha: 1).cgColor)
            ctx.addPath(ear)
            ctx.fillPath()
        }

        // Closed peaceful eye arc + cute nose
        ctx.setStrokeColor(NSColor(red: 0.22, green: 0.12, blue: 0.09, alpha: 1).cgColor)
        ctx.setLineWidth(2.0)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 20, y: -5))
        ctx.addQuadCurve(to: CGPoint(x: 29, y: -4), control: CGPoint(x: 24.5, y: -1))
        ctx.strokePath()

        ctx.setFillColor(NSColor(red: 0.20, green: 0.12, blue: 0.10, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 34, y: -1, width: 5, height: 4))
    }

    private func drawAwakeFox(_ fox: FoxCompanion, scale: Double, in ctx: CGContext) {
        let breath = sin(fox.breathePhase) * 1.4
        let isRunning = fox.activity == .running || fox.activity == .wandering
        let legSwing = isRunning ? sin(fox.stridePhase) * 11.0 : (fox.activity == .pouncing ? 12.0 : 0.0)
        let bodyBob = isRunning ? sin(fox.stridePhase * 2) * 1.5 : breath * 0.7

        // 1. Fluffy S-curved kitsune tail
        let sway = sin(fox.tailPhase) * (fox.activity == .petted || fox.activity == .celebrating ? 14.0 : 7.5)
        let tailLift = fox.activity == .alert ? -8.0 : (fox.activity == .petted ? -12.0 : 0.0)
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -20, y: 4 + bodyBob))
        tail.addCurve(
            to: CGPoint(x: -60, y: -22 + sway + tailLift),
            control1: CGPoint(x: -44, y: 8 + bodyBob),
            control2: CGPoint(x: -58, y: -4 + sway * 0.5 + tailLift)
        )
        tail.addCurve(
            to: CGPoint(x: -20, y: 14 + bodyBob),
            control1: CGPoint(x: -44, y: -30 + sway + tailLift),
            control2: CGPoint(x: -36, y: 18 + bodyBob)
        )
        tail.closeSubpath()
        ctx.saveGState()
        ctx.addPath(tail)
        ctx.clip()
        ctx.setFillColor(NSColor(red: 0.94, green: 0.47, blue: 0.20, alpha: 1).cgColor)
        ctx.fill(CGRect(x: -70, y: -45, width: 65, height: 75))
        // Glowing cream flame tip
        ctx.setFillColor(NSColor(red: 1.0, green: 0.96, blue: 0.89, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: -66, y: -30 + sway + tailLift, width: 22, height: 20))
        ctx.restoreGState()

        // 2. Far legs (behind torso)
        drawLeg(at: CGPoint(x: -16 - legSwing * 0.7, y: 12), angle: -legSwing * 0.03, darker: true, in: ctx)
        drawLeg(at: CGPoint(x: 11 + legSwing * 0.8, y: 12), angle: legSwing * 0.03, darker: true, in: ctx)

        // 3. Body torso (oval with subtle gradient shading)
        let torsoRect = CGRect(x: -26, y: -11 + bodyBob, width: 48, height: 30)
        ctx.saveGState()
        let torsoPath = CGPath(ellipseIn: torsoRect, transform: nil)
        ctx.addPath(torsoPath)
        ctx.clip()
        ctx.setFillColor(NSColor(red: 0.93, green: 0.46, blue: 0.19, alpha: 1).cgColor)
        ctx.fill(torsoRect)
        ctx.setFillColor(NSColor(red: 1.0, green: 0.62, blue: 0.34, alpha: 0.45).cgColor)
        ctx.fillEllipse(in: CGRect(x: -20, y: -13 + bodyBob, width: 38, height: 14))
        // Cream belly
        ctx.setFillColor(NSColor(red: 1.0, green: 0.95, blue: 0.87, alpha: 0.95).cgColor)
        ctx.fillEllipse(in: CGRect(x: -10, y: 8 + bodyBob, width: 32, height: 15))
        ctx.restoreGState()

        // 4. Fluffy cream chest ruff
        let ruff = CGMutablePath()
        ruff.move(to: CGPoint(x: 8, y: -6 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 24, y: 6 + bodyBob), control: CGPoint(x: 22, y: -6 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 16, y: 17 + bodyBob), control: CGPoint(x: 26, y: 14 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 5, y: 14 + bodyBob), control: CGPoint(x: 10, y: 20 + bodyBob))
        ruff.closeSubpath()
        ctx.setFillColor(NSColor(red: 1.0, green: 0.96, blue: 0.89, alpha: 1).cgColor)
        ctx.addPath(ruff)
        ctx.fillPath()

        // 5. Near legs (in front of torso)
        drawLeg(at: CGPoint(x: -12 + legSwing * 0.7, y: 14), angle: legSwing * 0.03, darker: false, in: ctx)
        drawLeg(at: CGPoint(x: 15 - legSwing * 0.8, y: 14), angle: -legSwing * 0.03, darker: false, in: ctx)

        // 6. Crimson spirit collar & tiny gold bell
        ctx.setStrokeColor(NSColor(red: 0.85, green: 0.20, blue: 0.24, alpha: 1).cgColor)
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 8, y: -7 + bodyBob))
        ctx.addQuadCurve(to: CGPoint(x: 22, y: -1 + bodyBob), control: CGPoint(x: 17, y: -2 + bodyBob))
        ctx.strokePath()

        ctx.setFillColor(NSColor(red: 1.0, green: 0.83, blue: 0.34, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 18, y: -1 + bodyBob, width: 7.5, height: 7.5))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.75).cgColor)
        ctx.fillEllipse(in: CGRect(x: 20, y: 0.5 + bodyBob, width: 2.2, height: 2.2))

        // 7. Expressive Head
        let headTilt: Double = switch fox.activity {
        case .alert, .waking: -0.10
        case .petted: 0.08 * sin(fox.activityTime * 8)
        case .celebrating: -0.07 * sin(fox.activityTime * 10)
        default: 0
        }
        ctx.saveGState()
        ctx.translateBy(x: 19, y: -16 + bodyBob)
        ctx.rotate(by: headTilt)

        // Far ear
        drawFoxEar(at: CGPoint(x: 2, y: -13), rotation: 0.14, perk: fox.activity == .alert ? -0.12 : 0, darker: true, in: ctx)

        // Head base
        ctx.setFillColor(NSColor(red: 0.95, green: 0.49, blue: 0.21, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: -17, y: -15, width: 36, height: 29))

        // Snout + cream cheeks
        ctx.setFillColor(NSColor(red: 0.95, green: 0.49, blue: 0.21, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 8, y: -5, width: 17, height: 13))

        let cheek = CGMutablePath()
        cheek.move(to: CGPoint(x: -5, y: 2))
        cheek.addQuadCurve(to: CGPoint(x: 24, y: 3), control: CGPoint(x: 10, y: -3))
        cheek.addQuadCurve(to: CGPoint(x: 12, y: 13), control: CGPoint(x: 22, y: 12))
        cheek.addQuadCurve(to: CGPoint(x: -7, y: 9), control: CGPoint(x: 1, y: 14))
        cheek.closeSubpath()
        ctx.setFillColor(NSColor(red: 1.0, green: 0.96, blue: 0.89, alpha: 1).cgColor)
        ctx.addPath(cheek)
        ctx.fillPath()

        // Near ear
        drawFoxEar(at: CGPoint(x: -9, y: -12), rotation: -0.18, perk: fox.activity == .alert ? -0.15 : 0, darker: false, in: ctx)

        // Cute nose
        ctx.setFillColor(NSColor(red: 0.19, green: 0.11, blue: 0.09, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 20.5, y: 0.5, width: 5.5, height: 4.5))

        // Soft cheek blush when petted or celebrating
        if fox.activity == .petted || fox.activity == .celebrating {
            ctx.setFillColor(NSColor(red: 1.0, green: 0.45, blue: 0.56, alpha: 0.48).cgColor)
            ctx.fillEllipse(in: CGRect(x: 1, y: 3, width: 8, height: 4.5))
        }

        // Expressive eyes
        if fox.activity == .petted || fox.activity == .celebrating {
            // Happy "^ ^" smile arc
            ctx.setStrokeColor(NSColor(red: 0.20, green: 0.11, blue: 0.09, alpha: 1).cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 3, y: -2))
            ctx.addQuadCurve(to: CGPoint(x: 11, y: -2), control: CGPoint(x: 7, y: -7))
            ctx.strokePath()
        } else if fox.isBlinking {
            ctx.setStrokeColor(NSColor(red: 0.20, green: 0.11, blue: 0.09, alpha: 1).cgColor)
            ctx.setLineWidth(2.0)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 3, y: -3))
            ctx.addLine(to: CGPoint(x: 11, y: -3))
            ctx.strokePath()
        } else {
            let eyeCenter = CGPoint(x: 7.5, y: -3.5)
            ctx.setFillColor(NSColor(red: 0.15, green: 0.09, blue: 0.08, alpha: 1).cgColor)
            let eyeSize: CGFloat = fox.activity == .waking || fox.activity == .alert ? 6.8 : 6.0
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - eyeSize * 0.5, y: eyeCenter.y - eyeSize * 0.5,
                                       width: eyeSize, height: eyeSize))

            // Subtle gaze tracking toward lookTarget
            var glanceX: CGFloat = 0.8
            var glanceY: CGFloat = -0.8
            if let look = fox.lookTarget {
                let dx = (look.x - fox.position.x) * fox.facing / (120 * scale)
                let dy = (look.y - fox.position.y) / (120 * scale)
                glanceX = CGFloat(min(1.6, max(-1.4, dx)))
                glanceY = CGFloat(min(1.4, max(-1.6, dy)))
            }
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x + glanceX - 1.1, y: eyeCenter.y + glanceY - 1.1,
                                       width: 2.3, height: 2.3))
        }

        ctx.restoreGState()
    }

    private func drawLeg(at origin: CGPoint, angle: Double, darker: Bool, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.rotate(by: angle)
        let fur = darker ? NSColor(red: 0.78, green: 0.35, blue: 0.14, alpha: 1)
                         : NSColor(red: 0.92, green: 0.45, blue: 0.19, alpha: 1)
        ctx.setFillColor(fur.cgColor)
        ctx.fill(CGRect(x: -4, y: -3, width: 8, height: 11))
        ctx.setFillColor(NSColor(red: 0.22, green: 0.13, blue: 0.10, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: -4.2, y: 5, width: 9.2, height: 5.5))
        ctx.restoreGState()
    }

    private func drawFoxEar(at point: CGPoint, rotation: Double, perk: Double, darker: Bool, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: point.x, y: point.y)
        ctx.rotate(by: rotation + perk)

        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: -7, y: 4))
        outer.addQuadCurve(to: CGPoint(x: 0, y: -17), control: CGPoint(x: -6, y: -8))
        outer.addQuadCurve(to: CGPoint(x: 7, y: 4), control: CGPoint(x: 6, y: -8))
        outer.closeSubpath()

        let base = darker ? NSColor(red: 0.80, green: 0.37, blue: 0.15, alpha: 1)
                          : NSColor(red: 0.94, green: 0.48, blue: 0.20, alpha: 1)
        ctx.setFillColor(base.cgColor)
        ctx.addPath(outer)
        ctx.fillPath()

        // Dark ear tip
        ctx.saveGState()
        ctx.addPath(outer)
        ctx.clip()
        ctx.setFillColor(NSColor(red: 0.22, green: 0.13, blue: 0.10, alpha: 1).cgColor)
        ctx.fill(CGRect(x: -8, y: -18, width: 16, height: 7))
        ctx.restoreGState()

        if !darker {
            let inner = CGMutablePath()
            inner.move(to: CGPoint(x: -3.5, y: 2))
            inner.addLine(to: CGPoint(x: 0, y: -9))
            inner.addLine(to: CGPoint(x: 3.5, y: 2))
            inner.closeSubpath()
            ctx.setFillColor(NSColor(red: 1.0, green: 0.93, blue: 0.84, alpha: 1).cgColor)
            ctx.addPath(inner)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    private func drawLures(_ lures: [FoxCompanion.Lure], scale: Double, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        for lure in lures {
            let bob = sin(lure.age * 5.2) * 4.5
            let center = CGPoint(x: lure.position.x, y: lure.position.y + bob)
            let radius = 24 * scale * (0.9 + 0.1 * sin(lure.age * 7.0))
            if let gradient = CGGradient(
                colorsSpace: space,
                colors: [
                    NSColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 0.85).cgColor,
                    NSColor(red: 1.0, green: 0.72, blue: 0.22, alpha: 0.28).cgColor,
                    NSColor(red: 1.0, green: 0.65, blue: 0.15, alpha: 0).cgColor,
                ] as CFArray,
                locations: [0, 0.35, 1]
            ) {
                ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                       endCenter: center, endRadius: radius, options: [])
            }
            ctx.setFillColor(NSColor(red: 1.0, green: 0.98, blue: 0.88, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 4 * scale, y: center.y - 4 * scale,
                                       width: 8 * scale, height: 8 * scale))
        }
    }

    // MARK: - Koi Pond

    private func drawPellets(_ pellets: [KoiCompanion.Pellet], scale: Double, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        for pellet in pellets {
            let fade = pellet.age > 14 ? max(0, 1.0 - (pellet.age - 14.0) / 2.0) : 1.0
            let bob = sin(pellet.age * 4.0) * 1.5
            let p = CGPoint(x: pellet.position.x, y: pellet.position.y + bob)
            if let gradient = CGGradient(
                colorsSpace: space,
                colors: [
                    NSColor(red: 1.0, green: 0.84, blue: 0.46, alpha: 0.55 * fade).cgColor,
                    NSColor(red: 1.0, green: 0.74, blue: 0.30, alpha: 0).cgColor,
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawRadialGradient(gradient, startCenter: p, startRadius: 0,
                                       endCenter: p, endRadius: 12 * scale, options: [])
            }
            ctx.setFillColor(NSColor(red: 0.96, green: 0.68, blue: 0.30, alpha: fade).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 3.6 * scale, y: p.y - 3.6 * scale,
                                       width: 7.2 * scale, height: 7.2 * scale))
        }
    }

    private func drawKoiSchool(_ school: [KoiCompanion.Fish], scale: Double, in ctx: CGContext) {
        for fish in school {
            drawKoi(fish, scale: scale, in: ctx)
        }
    }

    private func drawKoi(_ fish: KoiCompanion.Fish, scale: Double, in ctx: CGContext) {
        guard fish.spine.count >= 10 else { return }
        let widthProfile: [Double] = [0.46, 0.86, 1.00, 0.94, 0.78, 0.60, 0.44, 0.30, 0.18, 0.10]
        let halfWidth = 14.5 * scale * (fish.length / 120.0)

        // Build perpendicular normals along spine
        var leftPts: [CGPoint] = []
        var rightPts: [CGPoint] = []
        leftPts.reserveCapacity(fish.spine.count)
        rightPts.reserveCapacity(fish.spine.count)

        for i in fish.spine.indices {
            let cur = fish.spine[i]
            let prev = i > 0 ? fish.spine[i - 1] : cur
            let next = i + 1 < fish.spine.count ? fish.spine[i + 1] : cur
            let tx = (i == 0) ? cos(fish.angle) : (i == fish.spine.count - 1 ? prev.x - cur.x : prev.x - next.x)
            let ty = (i == 0) ? sin(fish.angle) : (i == fish.spine.count - 1 ? prev.y - cur.y : prev.y - next.y)
            let len = max(0.001, hypot(tx, ty))
            let nx = -ty / len
            let ny = tx / len
            let w = widthProfile[i] * halfWidth
            leftPts.append(CGPoint(x: cur.x + nx * w, y: cur.y + ny * w))
            rightPts.append(CGPoint(x: cur.x - nx * w, y: cur.y - ny * w))
        }

        let bodyPath = CGMutablePath()
        let snoutLead = CGPoint(
            x: fish.spine[0].x + cos(fish.angle) * halfWidth * 0.65,
            y: fish.spine[0].y + sin(fish.angle) * halfWidth * 0.65
        )
        bodyPath.move(to: rightPts[0])
        bodyPath.addQuadCurve(to: leftPts[0], control: snoutLead)
        for i in 1..<leftPts.count { bodyPath.addLine(to: leftPts[i]) }
        for i in stride(from: rightPts.count - 1, through: 0, by: -1) { bodyPath.addLine(to: rightPts[i]) }
        bodyPath.closeSubpath()

        // Underwater drop shadow
        ctx.saveGState()
        ctx.translateBy(x: 10 * scale, y: 15 * scale)
        ctx.addPath(bodyPath)
        ctx.setFillColor(NSColor(red: 0.01, green: 0.03, blue: 0.08, alpha: 0.34).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Rowing pectoral & pelvic fins
        drawFinPair(spine: fish.spine, index: 2, span: halfWidth * 2.1, finLen: halfWidth * 1.45,
                    row: sin(fish.swimPhase) * 0.25, alpha: 0.58, variant: fish.variant, in: ctx)
        drawFinPair(spine: fish.spine, index: 5, span: halfWidth * 1.25, finLen: halfWidth * 0.9,
                    row: sin(fish.swimPhase + 1.0) * 0.2, alpha: 0.48, variant: fish.variant, in: ctx)

        // Forked caudal tail fin at joint 9
        let tailBase = fish.spine[9]
        let preTail = fish.spine[8]
        let tailAngle = atan2(tailBase.y - preTail.y, tailBase.x - preTail.x) + sin(fish.swimPhase - 2.6) * 0.28
        let tailLen = 24.0 * scale
        let tail = CGMutablePath()
        tail.move(to: tailBase)
        tail.addQuadCurve(
            to: CGPoint(x: tailBase.x + cos(tailAngle + 0.52) * tailLen, y: tailBase.y + sin(tailAngle + 0.52) * tailLen),
            control: CGPoint(x: tailBase.x + cos(tailAngle + 0.15) * tailLen * 0.55, y: tailBase.y + sin(tailAngle + 0.15) * tailLen * 0.55)
        )
        tail.addQuadCurve(
            to: CGPoint(x: tailBase.x + cos(tailAngle) * tailLen * 0.52, y: tailBase.y + sin(tailAngle) * tailLen * 0.52),
            control: CGPoint(x: tailBase.x + cos(tailAngle + 0.24) * tailLen * 0.65, y: tailBase.y + sin(tailAngle + 0.24) * tailLen * 0.65)
        )
        tail.addQuadCurve(
            to: CGPoint(x: tailBase.x + cos(tailAngle - 0.52) * tailLen, y: tailBase.y + sin(tailAngle - 0.52) * tailLen),
            control: CGPoint(x: tailBase.x + cos(tailAngle - 0.24) * tailLen * 0.65, y: tailBase.y + sin(tailAngle - 0.24) * tailLen * 0.65)
        )
        tail.closeSubpath()
        ctx.setFillColor(finColor(for: fish.variant, alpha: 0.65).cgColor)
        ctx.addPath(tail)
        ctx.fillPath()

        // Main clipped body + pattern markings
        ctx.saveGState()
        ctx.addPath(bodyPath)
        ctx.clip()

        switch fish.variant {
        case .kohaku:
            ctx.setFillColor(NSColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[1], radius: halfWidth * 0.92, color: NSColor(red: 0.91, green: 0.23, blue: 0.12, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[4], radius: halfWidth * 1.05, color: NSColor(red: 0.91, green: 0.23, blue: 0.12, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[7], radius: halfWidth * 0.58, color: NSColor(red: 0.91, green: 0.23, blue: 0.12, alpha: 1), in: ctx)
        case .yamabuki:
            ctx.setFillColor(NSColor(red: 0.98, green: 0.77, blue: 0.22, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[3], radius: halfWidth * 1.10, color: NSColor(red: 1.0, green: 0.89, blue: 0.48, alpha: 0.7), in: ctx)
        case .showa:
            ctx.setFillColor(NSColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[2], radius: halfWidth * 0.95, color: NSColor(red: 0.13, green: 0.15, blue: 0.19, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[5], radius: halfWidth * 0.90, color: NSColor(red: 0.89, green: 0.22, blue: 0.12, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[7], radius: halfWidth * 0.60, color: NSColor(red: 0.13, green: 0.15, blue: 0.19, alpha: 1), in: ctx)
        }
        ctx.restoreGState()

        // Delicate rim + translucent dorsal fin ridge + eyes
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(bodyPath)
        ctx.strokePath()

        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(3.0 * scale)
        ctx.setLineCap(.round)
        ctx.move(to: fish.spine[3])
        for j in 4...7 { ctx.addLine(to: fish.spine[j]) }
        ctx.strokePath()

        let eyeAnchor = CGPoint(x: (fish.spine[0].x + fish.spine[1].x) * 0.5,
                                y: (fish.spine[0].y + fish.spine[1].y) * 0.5)
        let perpX = -sin(fish.angle)
        let perpY = cos(fish.angle)
        for sign in [-1.0, 1.0] {
            let ex = eyeAnchor.x + perpX * halfWidth * 0.62 * sign
            let ey = eyeAnchor.y + perpY * halfWidth * 0.62 * sign
            ctx.setFillColor(NSColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: ex - 2.3 * scale, y: ey - 2.3 * scale, width: 4.6 * scale, height: 4.6 * scale))
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: ex - 0.8 * scale, y: ey - 1.5 * scale, width: 1.6 * scale, height: 1.6 * scale))
        }
    }

    private func drawFinPair(spine: [CGPoint], index: Int, span: Double, finLen: Double,
                             row: Double, alpha: Double, variant: KoiCompanion.Variant, in ctx: CGContext) {
        let p = spine[index]
        let fwd = atan2(spine[index - 1].y - p.y, spine[index - 1].x - p.x)
        let color = finColor(for: variant, alpha: alpha).cgColor
        for sign in [-1.0, 1.0] {
            let finAngle = fwd + sign * (1.85 + row)
            let fin = CGMutablePath()
            fin.move(to: p)
            fin.addQuadCurve(
                to: CGPoint(x: p.x + cos(finAngle) * span, y: p.y + sin(finAngle) * span),
                control: CGPoint(x: p.x + cos(finAngle - sign * 0.45) * finLen,
                                 y: p.y + sin(finAngle - sign * 0.45) * finLen)
            )
            fin.addQuadCurve(
                to: CGPoint(x: p.x - cos(fwd) * finLen * 0.45, y: p.y - sin(fwd) * finLen * 0.45),
                control: CGPoint(x: p.x + cos(finAngle + sign * 0.25) * finLen * 0.85,
                                 y: p.y + sin(finAngle + sign * 0.25) * finLen * 0.85)
            )
            fin.closeSubpath()
            ctx.setFillColor(color)
            ctx.addPath(fin)
            ctx.fillPath()
        }
    }

    private func drawSpot(at center: CGPoint, radius: Double, color: NSColor, in ctx: CGContext) {
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                   width: radius * 2, height: radius * 2))
    }

    private func finColor(for variant: KoiCompanion.Variant, alpha: Double) -> NSColor {
        switch variant {
        case .kohaku, .showa: NSColor(red: 0.98, green: 0.98, blue: 1.0, alpha: alpha)
        case .yamabuki: NSColor(red: 1.0, green: 0.88, blue: 0.48, alpha: alpha)
        }
    }

    // MARK: - Ripples & Particles

    private func drawRipples(_ ripples: [CompanionRipple], in ctx: CGContext) {
        for ripple in ripples {
            let p = min(1, max(0, ripple.age / max(0.01, ripple.duration)))
            let eased = 1.0 - pow(1.0 - p, 2.2)
            let r = ripple.maxRadius * eased
            let alpha = (1.0 - p) * (1.0 - p) * 0.72
            let baseColor: NSColor = switch ripple.tint {
            case .gold: NSColor(red: 1.0, green: 0.86, blue: 0.44, alpha: alpha)
            case .cyan: NSColor(red: 0.42, green: 0.90, blue: 1.0, alpha: alpha)
            case .pink: NSColor(red: 1.0, green: 0.62, blue: 0.76, alpha: alpha)
            case .water: NSColor(red: 0.78, green: 0.94, blue: 1.0, alpha: alpha)
            }
            ctx.setStrokeColor(baseColor.cgColor)
            ctx.setLineWidth(max(1.0, 2.8 * (1.0 - p)))
            ctx.strokeEllipse(in: CGRect(x: ripple.center.x - r, y: ripple.center.y - r, width: r * 2, height: r * 2))

            if r > 18 {
                let r2 = r * 0.62
                ctx.setStrokeColor(baseColor.withAlphaComponent(alpha * 0.5).cgColor)
                ctx.setLineWidth(1.4)
                ctx.strokeEllipse(in: CGRect(x: ripple.center.x - r2, y: ripple.center.y - r2, width: r2 * 2, height: r2 * 2))
            }
        }
    }

    private func drawParticles(_ particles: [CompanionParticle], in ctx: CGContext) {
        for particle in particles {
            let p = min(1, max(0, particle.age / max(0.01, particle.duration)))
            let alpha = (1.0 - p) * smoothstep(0.0, 0.12, p)
            let pos = particle.position
            let sz = particle.size * (0.7 + 0.3 * sin(p * .pi))

            switch particle.kind {
            case .heart:
                drawHeart(at: pos, size: sz, alpha: alpha, in: ctx)
            case .star:
                drawStar(at: pos, size: sz, color: NSColor(red: 1.0, green: 0.90, blue: 0.42, alpha: alpha), in: ctx)
            case .sparkle:
                drawStar(at: pos, size: sz * 0.85, color: NSColor(red: 0.74, green: 0.95, blue: 1.0, alpha: alpha), in: ctx)
            case .dust:
                ctx.setFillColor(NSColor.white.withAlphaComponent(alpha * 0.42).cgColor)
                ctx.fillEllipse(in: CGRect(x: pos.x - sz * 0.5, y: pos.y - sz * 0.5, width: sz, height: sz))
            case .bubble:
                ctx.setStrokeColor(NSColor(red: 0.80, green: 0.96, blue: 1.0, alpha: alpha * 0.85).cgColor)
                ctx.setLineWidth(1.3)
                ctx.strokeEllipse(in: CGRect(x: pos.x - sz * 0.5, y: pos.y - sz * 0.5, width: sz, height: sz))
            case .droplet:
                ctx.setFillColor(NSColor(red: 0.62, green: 0.92, blue: 1.0, alpha: alpha * 0.85).cgColor)
                ctx.fillEllipse(in: CGRect(x: pos.x - sz * 0.35, y: pos.y - sz * 0.5, width: sz * 0.7, height: sz))
            case .alert:
                drawGlyph("!", at: pos, size: sz, color: NSColor(red: 1.0, green: 0.88, blue: 0.40, alpha: alpha))
            case .zzz:
                drawGlyph("z", at: pos, size: sz, color: NSColor(red: 0.82, green: 0.90, blue: 1.0, alpha: alpha * 0.88))
            }
        }
    }

    private func drawHeart(at center: CGPoint, size: Double, alpha: Double, in ctx: CGContext) {
        let s = size * 0.5
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y + s * 0.75))
        path.addCurve(to: CGPoint(x: center.x - s, y: center.y - s * 0.2),
                      control1: CGPoint(x: center.x - s * 0.95, y: center.y + s * 0.35),
                      control2: CGPoint(x: center.x - s, y: center.y - s * 0.05))
        path.addArc(center: CGPoint(x: center.x - s * 0.5, y: center.y - s * 0.35),
                    radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: false)
        path.addArc(center: CGPoint(x: center.x + s * 0.5, y: center.y - s * 0.35),
                    radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: false)
        path.addCurve(to: CGPoint(x: center.x, y: center.y + s * 0.75),
                      control1: CGPoint(x: center.x + s, y: center.y - s * 0.05),
                      control2: CGPoint(x: center.x + s * 0.95, y: center.y + s * 0.35))
        path.closeSubpath()
        ctx.setFillColor(NSColor(red: 1.0, green: 0.42, blue: 0.58, alpha: alpha).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func drawStar(at center: CGPoint, size: Double, color: NSColor, in ctx: CGContext) {
        let outer = size * 0.55
        let inner = outer * 0.32
        let path = CGMutablePath()
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4.0
            let r = (i % 2 == 0) ? outer : inner
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func drawGlyph(_ text: String, at center: CGPoint, size: Double, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: color,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let sz = str.size()
        str.draw(at: CGPoint(x: center.x - sz.width * 0.5, y: center.y - sz.height * 0.5))
    }

    private func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }
}
