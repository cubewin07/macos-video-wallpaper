import AppKit
import CoreGraphics
import WallpaperCore

/// Transparent Retina desktop view drawing interactive desktop companions (#17).
@MainActor
final class CompanionCanvasView: NSView {
    enum Mode {
        case fox(FoxCompanion)
        case koi(KoiCompanion)
        case jellyfish(JellyfishCompanion)
        case butterflies(ButterflyCompanion)
        case dragon(DragonCompanion)
    }

    let monitorIndex: Int
    let displaySeed: UInt64
    var mode: Mode
    var settings: InteractiveWallpaper {
        didSet {
            if settings.style != oldValue.style, settings.style.isCompanion {
                mode = Self.makeMode(for: settings.style, size: bounds.size, monitorIndex: monitorIndex, displaySeed: displaySeed)
                needsDisplay = true
            } else if settings.size != oldValue.size {
                needsDisplay = true
            }
        }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    init(frame: NSRect, settings: InteractiveWallpaper, monitorIndex: Int = 0, displaySeed: UInt64 = 0) {
        self.monitorIndex = monitorIndex
        self.displaySeed = displaySeed
        self.settings = settings
        self.mode = Self.makeMode(for: settings.style, size: frame.size, monitorIndex: monitorIndex, displaySeed: displaySeed)
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeMode(for style: InteractiveWallpaper.Style, size: CGSize,
                                 monitorIndex: Int, displaySeed: UInt64) -> Mode {
        switch style {
        case .koi:
            .koi(KoiCompanion(bounds: size, monitorIndex: monitorIndex, seed: displaySeed))
        case .jellyfish:
            .jellyfish(JellyfishCompanion(bounds: size, monitorIndex: monitorIndex, seed: displaySeed))
        case .butterflies:
            .butterflies(ButterflyCompanion(bounds: size, monitorIndex: monitorIndex, seed: displaySeed))
        case .dragon:
            .dragon(DragonCompanion(bounds: size, monitorIndex: monitorIndex, seed: displaySeed))
        case .fox, .ripple, .bloom, .sparks:
            .fox(FoxCompanion(bounds: size, monitorIndex: monitorIndex, seed: displaySeed))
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
        case .jellyfish(var jellyfish):
            jellyfish.resize(to: size)
            mode = .jellyfish(jellyfish)
        case .butterflies(var butterflies):
            butterflies.resize(to: size)
            mode = .butterflies(butterflies)
        case .dragon(var dragon):
            dragon.resize(to: size)
            mode = .dragon(dragon)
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
        case .jellyfish(var jellyfish):
            jellyfish.handleClick(at: localPoint, settings: settings)
            mode = .jellyfish(jellyfish)
        case .butterflies(var butterflies):
            butterflies.handleClick(at: localPoint, settings: settings)
            mode = .butterflies(butterflies)
        case .dragon(var dragon):
            dragon.handleClick(at: localPoint, settings: settings)
            mode = .dragon(dragon)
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
        case .jellyfish(var jellyfish):
            jellyfish.step(dt: dt, settings: settings)
            mode = .jellyfish(jellyfish)
        case .butterflies(var butterflies):
            butterflies.step(dt: dt, settings: settings)
            mode = .butterflies(butterflies)
        case .dragon(var dragon):
            dragon.step(dt: dt, settings: settings)
            mode = .dragon(dragon)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let scale = CompanionMath.scaleFactor(for: settings.size)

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
        case .jellyfish(let jellyfish):
            drawRipples(jellyfish.ripples, in: ctx)
            drawPlankton(jellyfish.plankton, scale: scale, in: ctx)
            drawJellyfishSchool(jellyfish.jellies, scale: scale, in: ctx)
            drawParticles(jellyfish.particles, in: ctx)
        case .butterflies(let butterflies):
            drawRipples(butterflies.ripples, in: ctx)
            drawBlossoms(butterflies.blossoms, scale: scale, in: ctx)
            drawButterflies(butterflies.butterflies, scale: scale, in: ctx)
            drawParticles(butterflies.particles, in: ctx)
        case .dragon(let dragon):
            drawRipples(dragon.ripples, in: ctx)
            drawPearls(dragon.pearls, element: dragon.element, scale: scale, in: ctx)
            drawDragon(dragon, scale: scale, in: ctx)
            drawParticles(dragon.particles, in: ctx)
        }
    }

    // MARK: - Spirit Fox

    private struct FoxPalette {
        let auraStart: NSColor
        let auraEnd: NSColor
        let trailColor: NSColor
        let tailStops: [NSColor]
        let tailTipCream: NSColor
        let bodyStops: [NSColor]
        let sleepStops: [NSColor]
        let headStops: [NSColor]
        let cheekCream: NSColor
        let legLight: NSColor
        let legDark: NSColor
        let sockDark: NSColor
        let earLight: NSColor
        let earDark: NSColor
        let earInner: NSColor
        let collarColor: NSColor
        let ribbonColor: NSColor
        let bellColor: NSColor
        let eyeMarkColor: NSColor
        let irisColor: NSColor

        static func palette(for coat: FoxCompanion.Coat) -> FoxPalette {
            switch coat {
            case .amber:
                return FoxPalette(
                    auraStart: NSColor(red: 1.0, green: 0.72, blue: 0.32, alpha: 0.16),
                    auraEnd: NSColor(red: 1.0, green: 0.60, blue: 0.24, alpha: 0.0),
                    trailColor: NSColor(red: 1.0, green: 0.84, blue: 0.46, alpha: 1),
                    tailStops: [
                        NSColor(red: 0.78, green: 0.30, blue: 0.10, alpha: 1),
                        NSColor(red: 0.95, green: 0.47, blue: 0.19, alpha: 1),
                        NSColor(red: 1.00, green: 0.65, blue: 0.30, alpha: 1),
                    ],
                    tailTipCream: NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1),
                    bodyStops: [
                        NSColor(red: 1.00, green: 0.60, blue: 0.29, alpha: 1),
                        NSColor(red: 0.92, green: 0.42, blue: 0.14, alpha: 1),
                        NSColor(red: 0.74, green: 0.25, blue: 0.08, alpha: 1),
                    ],
                    sleepStops: [
                        NSColor(red: 0.98, green: 0.56, blue: 0.25, alpha: 1),
                        NSColor(red: 0.84, green: 0.36, blue: 0.13, alpha: 1),
                    ],
                    headStops: [
                        NSColor(red: 1.00, green: 0.62, blue: 0.30, alpha: 1),
                        NSColor(red: 0.93, green: 0.45, blue: 0.17, alpha: 1),
                    ],
                    cheekCream: NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1),
                    legLight: NSColor(red: 0.91, green: 0.43, blue: 0.16, alpha: 1),
                    legDark: NSColor(red: 0.74, green: 0.30, blue: 0.11, alpha: 1),
                    sockDark: NSColor(red: 0.21, green: 0.12, blue: 0.09, alpha: 1),
                    earLight: NSColor(red: 0.95, green: 0.48, blue: 0.20, alpha: 1),
                    earDark: NSColor(red: 0.78, green: 0.35, blue: 0.14, alpha: 1),
                    earInner: NSColor(red: 1.0, green: 0.94, blue: 0.85, alpha: 1),
                    collarColor: NSColor(red: 0.88, green: 0.21, blue: 0.26, alpha: 1),
                    ribbonColor: NSColor(red: 0.78, green: 0.16, blue: 0.22, alpha: 1),
                    bellColor: NSColor(red: 1.0, green: 0.84, blue: 0.34, alpha: 1),
                    eyeMarkColor: NSColor(red: 0.86, green: 0.22, blue: 0.24, alpha: 0.72),
                    irisColor: NSColor(red: 0.96, green: 0.67, blue: 0.18, alpha: 1)
                )
            case .arctic:
                return FoxPalette(
                    auraStart: NSColor(red: 0.62, green: 0.88, blue: 1.0, alpha: 0.18),
                    auraEnd: NSColor(red: 0.46, green: 0.76, blue: 1.0, alpha: 0.0),
                    trailColor: NSColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 1),
                    tailStops: [
                        NSColor(red: 0.72, green: 0.82, blue: 0.92, alpha: 1),
                        NSColor(red: 0.88, green: 0.94, blue: 0.99, alpha: 1),
                        NSColor(red: 0.98, green: 0.99, blue: 1.00, alpha: 1),
                    ],
                    tailTipCream: NSColor(red: 0.82, green: 0.95, blue: 1.0, alpha: 1),
                    bodyStops: [
                        NSColor(red: 0.97, green: 0.99, blue: 1.00, alpha: 1),
                        NSColor(red: 0.85, green: 0.91, blue: 0.97, alpha: 1),
                        NSColor(red: 0.68, green: 0.77, blue: 0.88, alpha: 1),
                    ],
                    sleepStops: [
                        NSColor(red: 0.95, green: 0.98, blue: 1.0, alpha: 1),
                        NSColor(red: 0.77, green: 0.85, blue: 0.94, alpha: 1),
                    ],
                    headStops: [
                        NSColor(red: 0.98, green: 0.99, blue: 1.0, alpha: 1),
                        NSColor(red: 0.87, green: 0.92, blue: 0.98, alpha: 1),
                    ],
                    cheekCream: NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1),
                    legLight: NSColor(red: 0.86, green: 0.91, blue: 0.97, alpha: 1),
                    legDark: NSColor(red: 0.69, green: 0.77, blue: 0.86, alpha: 1),
                    sockDark: NSColor(red: 0.32, green: 0.40, blue: 0.52, alpha: 1),
                    earLight: NSColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 1),
                    earDark: NSColor(red: 0.74, green: 0.82, blue: 0.90, alpha: 1),
                    earInner: NSColor(red: 0.96, green: 0.85, blue: 0.90, alpha: 1),
                    collarColor: NSColor(red: 0.24, green: 0.58, blue: 0.92, alpha: 1),
                    ribbonColor: NSColor(red: 0.18, green: 0.45, blue: 0.80, alpha: 1),
                    bellColor: NSColor(red: 0.86, green: 0.94, blue: 1.0, alpha: 1),
                    eyeMarkColor: NSColor(red: 0.30, green: 0.66, blue: 0.96, alpha: 0.75),
                    irisColor: NSColor(red: 0.34, green: 0.78, blue: 0.98, alpha: 1)
                )
            case .sakura:
                return FoxPalette(
                    auraStart: NSColor(red: 1.0, green: 0.68, blue: 0.82, alpha: 0.17),
                    auraEnd: NSColor(red: 1.0, green: 0.56, blue: 0.76, alpha: 0.0),
                    trailColor: NSColor(red: 1.0, green: 0.80, blue: 0.90, alpha: 1),
                    tailStops: [
                        NSColor(red: 0.86, green: 0.42, blue: 0.56, alpha: 1),
                        NSColor(red: 0.97, green: 0.66, blue: 0.76, alpha: 1),
                        NSColor(red: 1.00, green: 0.82, blue: 0.88, alpha: 1),
                    ],
                    tailTipCream: NSColor(red: 1.0, green: 0.96, blue: 0.98, alpha: 1),
                    bodyStops: [
                        NSColor(red: 1.00, green: 0.76, blue: 0.84, alpha: 1),
                        NSColor(red: 0.95, green: 0.56, blue: 0.69, alpha: 1),
                        NSColor(red: 0.80, green: 0.38, blue: 0.52, alpha: 1),
                    ],
                    sleepStops: [
                        NSColor(red: 0.99, green: 0.72, blue: 0.82, alpha: 1),
                        NSColor(red: 0.86, green: 0.46, blue: 0.60, alpha: 1),
                    ],
                    headStops: [
                        NSColor(red: 1.00, green: 0.78, blue: 0.86, alpha: 1),
                        NSColor(red: 0.95, green: 0.58, blue: 0.71, alpha: 1),
                    ],
                    cheekCream: NSColor(red: 1.0, green: 0.96, blue: 0.97, alpha: 1),
                    legLight: NSColor(red: 0.95, green: 0.58, blue: 0.70, alpha: 1),
                    legDark: NSColor(red: 0.78, green: 0.40, blue: 0.54, alpha: 1),
                    sockDark: NSColor(red: 0.46, green: 0.22, blue: 0.34, alpha: 1),
                    earLight: NSColor(red: 0.98, green: 0.66, blue: 0.76, alpha: 1),
                    earDark: NSColor(red: 0.82, green: 0.44, blue: 0.57, alpha: 1),
                    earInner: NSColor(red: 1.0, green: 0.92, blue: 0.95, alpha: 1),
                    collarColor: NSColor(red: 0.62, green: 0.22, blue: 0.52, alpha: 1),
                    ribbonColor: NSColor(red: 0.52, green: 0.17, blue: 0.44, alpha: 1),
                    bellColor: NSColor(red: 1.0, green: 0.88, blue: 0.50, alpha: 1),
                    eyeMarkColor: NSColor(red: 0.88, green: 0.24, blue: 0.48, alpha: 0.75),
                    irisColor: NSColor(red: 0.98, green: 0.44, blue: 0.66, alpha: 1)
                )
            case .midnight:
                return FoxPalette(
                    auraStart: NSColor(red: 0.58, green: 0.50, blue: 1.0, alpha: 0.20),
                    auraEnd: NSColor(red: 0.42, green: 0.34, blue: 0.92, alpha: 0.0),
                    trailColor: NSColor(red: 0.72, green: 0.64, blue: 1.0, alpha: 1),
                    tailStops: [
                        NSColor(red: 0.18, green: 0.20, blue: 0.38, alpha: 1),
                        NSColor(red: 0.30, green: 0.33, blue: 0.58, alpha: 1),
                        NSColor(red: 0.46, green: 0.44, blue: 0.78, alpha: 1),
                    ],
                    tailTipCream: NSColor(red: 0.84, green: 0.88, blue: 1.0, alpha: 1),
                    bodyStops: [
                        NSColor(red: 0.34, green: 0.36, blue: 0.60, alpha: 1),
                        NSColor(red: 0.22, green: 0.24, blue: 0.44, alpha: 1),
                        NSColor(red: 0.14, green: 0.15, blue: 0.30, alpha: 1),
                    ],
                    sleepStops: [
                        NSColor(red: 0.30, green: 0.32, blue: 0.55, alpha: 1),
                        NSColor(red: 0.17, green: 0.18, blue: 0.36, alpha: 1),
                    ],
                    headStops: [
                        NSColor(red: 0.36, green: 0.38, blue: 0.62, alpha: 1),
                        NSColor(red: 0.24, green: 0.25, blue: 0.46, alpha: 1),
                    ],
                    cheekCream: NSColor(red: 0.84, green: 0.87, blue: 0.98, alpha: 1),
                    legLight: NSColor(red: 0.28, green: 0.30, blue: 0.52, alpha: 1),
                    legDark: NSColor(red: 0.18, green: 0.19, blue: 0.36, alpha: 1),
                    sockDark: NSColor(red: 0.09, green: 0.10, blue: 0.18, alpha: 1),
                    earLight: NSColor(red: 0.33, green: 0.35, blue: 0.58, alpha: 1),
                    earDark: NSColor(red: 0.20, green: 0.22, blue: 0.40, alpha: 1),
                    earInner: NSColor(red: 0.72, green: 0.68, blue: 0.96, alpha: 1),
                    collarColor: NSColor(red: 0.48, green: 0.32, blue: 0.92, alpha: 1),
                    ribbonColor: NSColor(red: 0.38, green: 0.24, blue: 0.78, alpha: 1),
                    bellColor: NSColor(red: 0.92, green: 0.84, blue: 1.0, alpha: 1),
                    eyeMarkColor: NSColor(red: 0.66, green: 0.54, blue: 1.0, alpha: 0.82),
                    irisColor: NSColor(red: 0.72, green: 0.62, blue: 1.0, alpha: 1)
                )
            case .golden:
                return FoxPalette(
                    auraStart: NSColor(red: 1.0, green: 0.86, blue: 0.36, alpha: 0.18),
                    auraEnd: NSColor(red: 0.98, green: 0.74, blue: 0.22, alpha: 0.0),
                    trailColor: NSColor(red: 1.0, green: 0.92, blue: 0.48, alpha: 1),
                    tailStops: [
                        NSColor(red: 0.80, green: 0.54, blue: 0.10, alpha: 1),
                        NSColor(red: 0.96, green: 0.74, blue: 0.22, alpha: 1),
                        NSColor(red: 1.00, green: 0.86, blue: 0.40, alpha: 1),
                    ],
                    tailTipCream: NSColor(red: 1.0, green: 0.99, blue: 0.90, alpha: 1),
                    bodyStops: [
                        NSColor(red: 1.00, green: 0.84, blue: 0.34, alpha: 1),
                        NSColor(red: 0.94, green: 0.68, blue: 0.18, alpha: 1),
                        NSColor(red: 0.76, green: 0.48, blue: 0.08, alpha: 1),
                    ],
                    sleepStops: [
                        NSColor(red: 0.99, green: 0.80, blue: 0.30, alpha: 1),
                        NSColor(red: 0.84, green: 0.58, blue: 0.12, alpha: 1),
                    ],
                    headStops: [
                        NSColor(red: 1.00, green: 0.86, blue: 0.36, alpha: 1),
                        NSColor(red: 0.94, green: 0.70, blue: 0.20, alpha: 1),
                    ],
                    cheekCream: NSColor(red: 1.0, green: 0.98, blue: 0.88, alpha: 1),
                    legLight: NSColor(red: 0.94, green: 0.70, blue: 0.20, alpha: 1),
                    legDark: NSColor(red: 0.76, green: 0.50, blue: 0.10, alpha: 1),
                    sockDark: NSColor(red: 0.30, green: 0.20, blue: 0.08, alpha: 1),
                    earLight: NSColor(red: 0.98, green: 0.76, blue: 0.26, alpha: 1),
                    earDark: NSColor(red: 0.80, green: 0.54, blue: 0.12, alpha: 1),
                    earInner: NSColor(red: 1.0, green: 0.96, blue: 0.84, alpha: 1),
                    collarColor: NSColor(red: 0.16, green: 0.62, blue: 0.48, alpha: 1),
                    ribbonColor: NSColor(red: 0.12, green: 0.48, blue: 0.38, alpha: 1),
                    bellColor: NSColor(red: 1.0, green: 0.92, blue: 0.46, alpha: 1),
                    eyeMarkColor: NSColor(red: 0.20, green: 0.72, blue: 0.56, alpha: 0.75),
                    irisColor: NSColor(red: 0.24, green: 0.78, blue: 0.58, alpha: 1)
                )
            }
        }
    }

    private func drawFox(_ fox: FoxCompanion, scale: CGFloat, in ctx: CGContext) {
        let palette = FoxPalette.palette(for: fox.coat)
        drawFoxTrail(fox.trail, palette: palette, scale: scale, in: ctx)

        // Ground contact shadow + ambient spirit aura
        let shadowScale = max(0.35, 1.0 - fox.jumpHeight / (155.0 * scale))
        let shadowRect = CGRect(
            x: fox.position.x - 42 * scale * shadowScale,
            y: fox.position.y + 18 * scale,
            width: 84 * scale * shadowScale,
            height: 17 * scale * shadowScale
        )
        ctx.saveGState()
        ctx.setFillColor(NSColor(red: 0.03, green: 0.02, blue: 0.07, alpha: 0.36 * shadowScale).cgColor)
        ctx.fillEllipse(in: shadowRect)

        let auraCenter = CGPoint(x: fox.position.x, y: fox.position.y - fox.jumpHeight - 4 * scale)
        let auraRadius = 56 * scale
        if let aura = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                palette.auraStart.cgColor,
                palette.auraEnd.cgColor,
            ] as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawRadialGradient(aura, startCenter: auraCenter, startRadius: 0,
                                   endCenter: auraCenter, endRadius: auraRadius, options: [])
        }
        ctx.restoreGState()

        if fox.activity != .sleeping {
            drawFoxTail(fox.tailSpine, palette: palette, scale: scale, in: ctx)
        }

        ctx.saveGState()
        ctx.translateBy(x: fox.position.x, y: fox.position.y - fox.jumpHeight)
        if abs(fox.flipAngle) > 0.001 {
            ctx.rotate(by: fox.flipAngle)
        }
        let hScale = CGFloat(fox.facingSmooth * fox.squashX) * scale
        ctx.scaleBy(x: hScale, y: CGFloat(fox.squashY) * scale)
        if abs(fox.bodyPitch) > 0.001 && fox.activity != .sleeping {
            ctx.rotate(by: fox.bodyPitch)
        }

        if fox.activity == .sleeping {
            drawSleepingFox(breathe: fox.breathePhase, palette: palette, in: ctx)
        } else {
            drawAwakeFox(fox, palette: palette, scale: scale, in: ctx)
        }
        ctx.restoreGState()

        if fox.activity == .sleeping {
            drawFoxTail(fox.tailSpine, palette: palette, scale: scale, in: ctx)
        }
    }

    private func drawFoxTrail(_ trail: [FoxCompanion.TrailPoint], palette: FoxPalette, scale: Double, in ctx: CGContext) {
        guard trail.count >= 2 else { return }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for i in 1..<trail.count {
            let a = trail[i - 1]
            let b = trail[i]
            let life = max(0, 1.0 - b.age / max(0.01, b.duration))
            let t = Double(i) / Double(trail.count - 1)
            let alpha = life * life * t * 0.42
            guard alpha > 0.01 else { continue }
            ctx.setStrokeColor(palette.trailColor.withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(CGFloat((3.0 + 9.0 * t) * life * scale))
            ctx.move(to: a.position)
            ctx.addLine(to: b.position)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawFoxTail(_ spine: [CGPoint], palette: FoxPalette, scale: Double, in ctx: CGContext) {
        guard spine.count >= 4 else { return }
        let widthProfile: [Double] = [0.34, 0.62, 0.90, 1.00, 0.94, 0.76, 0.46, 0.16]
        let maxHalf = 16.5 * scale

        var leftPts: [CGPoint] = []
        var rightPts: [CGPoint] = []
        leftPts.reserveCapacity(spine.count)
        rightPts.reserveCapacity(spine.count)

        for i in spine.indices {
            let cur = spine[i]
            let prev = i > 0 ? spine[i - 1] : cur
            let next = i + 1 < spine.count ? spine[i + 1] : cur
            let tx = (i == 0) ? (next.x - cur.x) : (i == spine.count - 1 ? (cur.x - prev.x) : (next.x - prev.x))
            let ty = (i == 0) ? (next.y - cur.y) : (i == spine.count - 1 ? (cur.y - prev.y) : (next.y - prev.y))
            let len = max(0.001, hypot(tx, ty))
            let nx = -ty / len
            let ny = tx / len
            let frac = widthProfile[min(i, widthProfile.count - 1)]
            let w = frac * maxHalf
            leftPts.append(CGPoint(x: cur.x + nx * w, y: cur.y + ny * w))
            rightPts.append(CGPoint(x: cur.x - nx * w, y: cur.y - ny * w))
        }

        let end = spine[spine.count - 1]
        let beforeEnd = spine[spine.count - 2]
        let tipAngle = atan2(end.y - beforeEnd.y, end.x - beforeEnd.x)
        let tip = CGPoint(x: end.x + cos(tipAngle) * 12 * scale, y: end.y + sin(tipAngle) * 12 * scale)

        let path = CGMutablePath()
        path.move(to: rightPts[0])
        path.addLine(to: leftPts[0])
        for i in 1..<leftPts.count {
            let prev = leftPts[i - 1]
            let cur = leftPts[i]
            let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        path.addLine(to: leftPts[leftPts.count - 1])
        path.addQuadCurve(to: rightPts[rightPts.count - 1], control: tip)
        for i in stride(from: rightPts.count - 2, through: 0, by: -1) {
            let prev = rightPts[i + 1]
            let cur = rightPts[i]
            let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        path.addLine(to: rightPts[0])
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let space = CGColorSpaceCreateDeviceRGB()
        if let gradient = CGGradient(
            colorsSpace: space,
            colors: palette.tailStops.map(\.cgColor) as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawLinearGradient(gradient, start: spine[0], end: tip, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        // Cream flame tip across the outer 38% of the tail
        let splitIdx = max(1, spine.count - 3)
        let tipAnchor = spine[splitIdx]
        let tipRadius = hypot(tip.x - tipAnchor.x, tip.y - tipAnchor.y)
        if let creamGrad = CGGradient(
            colorsSpace: space,
            colors: [
                palette.tailTipCream.cgColor,
                palette.tailTipCream.withAlphaComponent(0.0).cgColor,
            ] as CFArray,
            locations: [0.45, 1.0]
        ) {
            ctx.drawRadialGradient(creamGrad, startCenter: tip, startRadius: 0,
                                   endCenter: tip, endRadius: tipRadius * 1.05, options: [])
        }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSleepingFox(breathe: Double, palette: FoxPalette, in ctx: CGContext) {
        let breath = 1.0 + 0.03 * sin(breathe)
        ctx.scaleBy(x: 1.0 + (1.0 - breath) * 0.35, y: breath)

        // Curled crescent silhouette with gradient fur
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -36, y: 12))
        body.addCurve(to: CGPoint(x: 8, y: -15),
                      control1: CGPoint(x: -40, y: -10),
                      control2: CGPoint(x: -14, y: -19))
        body.addCurve(to: CGPoint(x: 34, y: 11),
                      control1: CGPoint(x: 28, y: -13),
                      control2: CGPoint(x: 38, y: -1))
        body.addCurve(to: CGPoint(x: -36, y: 12),
                      control1: CGPoint(x: 24, y: 24),
                      control2: CGPoint(x: -22, y: 24))
        body.closeSubpath()

        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: palette.sleepStops.map(\.cgColor) as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: -10, y: -18), end: CGPoint(x: 0, y: 22), options: [])
        }
        ctx.restoreGState()

        // Tucked head & cream cheek fur
        let head = CGMutablePath()
        head.move(to: CGPoint(x: 4, y: 4))
        head.addCurve(to: CGPoint(x: 32, y: -6), control1: CGPoint(x: 8, y: -16), control2: CGPoint(x: 26, y: -18))
        head.addQuadCurve(to: CGPoint(x: 38, y: 4), control: CGPoint(x: 38, y: -1))
        head.addCurve(to: CGPoint(x: 6, y: 14), control1: CGPoint(x: 31, y: 15), control2: CGPoint(x: 16, y: 17))
        head.closeSubpath()
        ctx.setFillColor(palette.headStops[1].cgColor)
        ctx.addPath(head)
        ctx.fillPath()

        let cheek = CGMutablePath()
        cheek.move(to: CGPoint(x: 12, y: 4))
        cheek.addQuadCurve(to: CGPoint(x: 37, y: 4), control: CGPoint(x: 26, y: 0))
        cheek.addQuadCurve(to: CGPoint(x: 14, y: 14), control: CGPoint(x: 30, y: 14))
        cheek.closeSubpath()
        ctx.setFillColor(palette.cheekCream.cgColor)
        ctx.addPath(cheek)
        ctx.fillPath()

        drawFoxEar(at: CGPoint(x: 10, y: -11), rotation: -0.75, perk: 0, darker: true, palette: palette, in: ctx)
        drawFoxEar(at: CGPoint(x: 22, y: -12), rotation: -0.45, perk: 0, darker: false, palette: palette, in: ctx)

        ctx.setStrokeColor(NSColor(red: 0.22, green: 0.12, blue: 0.09, alpha: 1).cgColor)
        ctx.setLineWidth(1.9)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 21, y: -2))
        ctx.addQuadCurve(to: CGPoint(x: 30, y: -1), control: CGPoint(x: 25.5, y: 2.5))
        ctx.strokePath()

        ctx.setFillColor(NSColor(red: 0.19, green: 0.11, blue: 0.09, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 35, y: 2, width: 4.8, height: 3.6))
    }

    private func drawAwakeFox(_ fox: FoxCompanion, palette: FoxPalette, scale: Double, in ctx: CGContext) {
        let breath = sin(fox.breathePhase) * 1.2
        let isMobile = fox.activity == .running || fox.activity == .pouncing || fox.activity == .zoomies || fox.activity == .wandering
        let speedMag = hypot(fox.velocity.x, fox.velocity.y)
        let motionFactor = fox.activity == .pouncing ? 1.0 : min(1.0, speedMag / 140.0)
        let bodyBob = isMobile ? sin(fox.stridePhase * 2) * 1.4 * motionFactor : breath * 0.65

        let hindFarPose = fox.activity == .pouncing ? 0.55 : (isMobile ? sin(fox.stridePhase + 2.65) * 0.62 * motionFactor : -0.15)
        let frontFarPose = fox.activity == .pouncing ? -0.58 : (isMobile ? sin(fox.stridePhase) * 0.62 * motionFactor : 0.06)
        let hindNearPose = fox.activity == .pouncing ? 0.42 : (isMobile ? sin(fox.stridePhase + 3.20) * 0.62 * motionFactor : 0.12)
        let frontNearPose = fox.activity == .pouncing ? -0.45 : (isMobile ? sin(fox.stridePhase + 0.55) * 0.62 * motionFactor : -0.05)

        // 1. Far legs
        drawTaperedFoxLeg(at: CGPoint(x: -18, y: 9 + bodyBob), thighAngle: hindFarPose, isHind: true, darker: true, palette: palette, in: ctx)
        drawTaperedFoxLeg(at: CGPoint(x: 11, y: 9 + bodyBob), thighAngle: frontFarPose, isHind: false, darker: true, palette: palette, in: ctx)

        // 2. Continuous sculpted Fox torso + gradient fur
        let waistDip = isMobile ? -1.5 : 2.0
        let torso = CGMutablePath()
        torso.move(to: CGPoint(x: -26, y: 10 + bodyBob))
        torso.addCurve(
            to: CGPoint(x: 14, y: -12 + bodyBob),
            control1: CGPoint(x: -30, y: -10 + bodyBob),
            control2: CGPoint(x: -6, y: -14 + waistDip + bodyBob)
        )
        torso.addCurve(
            to: CGPoint(x: 25, y: 9 + bodyBob),
            control1: CGPoint(x: 24, y: -10 + bodyBob),
            control2: CGPoint(x: 28, y: 2 + bodyBob)
        )
        torso.addCurve(
            to: CGPoint(x: -26, y: 10 + bodyBob),
            control1: CGPoint(x: 10, y: 20 + bodyBob),
            control2: CGPoint(x: -14, y: 21 + bodyBob)
        )
        torso.closeSubpath()

        ctx.saveGState()
        ctx.addPath(torso)
        ctx.clip()
        if let furGrad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: palette.bodyStops.map(\.cgColor) as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawLinearGradient(furGrad, start: CGPoint(x: 0, y: -14), end: CGPoint(x: 0, y: 21), options: [])
        }
        // Cream belly & chest undercoat
        ctx.setFillColor(palette.cheekCream.withAlphaComponent(0.96).cgColor)
        ctx.fillEllipse(in: CGRect(x: -10, y: 7 + bodyBob, width: 34, height: 15))
        ctx.restoreGState()

        // Fluffy scalloped chest ruff
        let ruff = CGMutablePath()
        ruff.move(to: CGPoint(x: 8, y: -8 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 26, y: 3 + bodyBob), control: CGPoint(x: 22, y: -8 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 21, y: 11 + bodyBob), control: CGPoint(x: 28, y: 7 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 13, y: 17 + bodyBob), control: CGPoint(x: 22, y: 16 + bodyBob))
        ruff.addQuadCurve(to: CGPoint(x: 3, y: 13 + bodyBob), control: CGPoint(x: 6, y: 19 + bodyBob))
        ruff.closeSubpath()
        ctx.setFillColor(palette.cheekCream.cgColor)
        ctx.addPath(ruff)
        ctx.fillPath()

        // 3. Near tapered legs
        drawTaperedFoxLeg(at: CGPoint(x: -14, y: 11 + bodyBob), thighAngle: hindNearPose, isHind: true, darker: false, palette: palette, in: ctx)
        drawTaperedFoxLeg(at: CGPoint(x: 15, y: 11 + bodyBob), thighAngle: frontNearPose, isHind: false, darker: false, palette: palette, in: ctx)

        // 4. Spirit collar with silk ribbon tails & gleaming bell
        let ribbonFlow = sin(fox.tailPhase) * 3.0
        let ribbon = CGMutablePath()
        ribbon.move(to: CGPoint(x: 10, y: -6 + bodyBob))
        ribbon.addQuadCurve(to: CGPoint(x: -2, y: -3 + ribbonFlow + bodyBob), control: CGPoint(x: 4, y: -2 + bodyBob))
        ribbon.addQuadCurve(to: CGPoint(x: 8, y: -2 + bodyBob), control: CGPoint(x: 3, y: 1 + ribbonFlow + bodyBob))
        ribbon.closeSubpath()
        ctx.setFillColor(palette.ribbonColor.cgColor)
        ctx.addPath(ribbon)
        ctx.fillPath()

        ctx.setStrokeColor(palette.collarColor.cgColor)
        ctx.setLineWidth(4.2)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 9, y: -8 + bodyBob))
        ctx.addQuadCurve(to: CGPoint(x: 23, y: -1 + bodyBob), control: CGPoint(x: 18, y: -2 + bodyBob))
        ctx.strokePath()

        ctx.setFillColor(palette.bellColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: 19, y: -1 + bodyBob, width: 7.5, height: 7.5))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.8).cgColor)
        ctx.fillEllipse(in: CGRect(x: 20.6, y: 0.5 + bodyBob, width: 2.3, height: 2.3))

        // 5. Sleek Sculpted Kitsune Head
        let headTilt: Double = switch fox.activity {
        case .alert, .waking: -0.11
        case .petted: 0.08 * sin(fox.activityTime * 8)
        case .celebrating: -0.07 * sin(fox.activityTime * 10)
        default: 0
        }
        let earSweep = isMobile ? -0.34 : (fox.activity == .alert ? 0.10 : 0.0)
        ctx.saveGState()
        ctx.translateBy(x: 20, y: -17 + bodyBob)
        ctx.rotate(by: headTilt)

        // Far ear
        drawFoxEar(at: CGPoint(x: 3, y: -13), rotation: 0.10 - earSweep * 0.5, perk: fox.activity == .alert ? -0.10 : 0, darker: true, palette: palette, in: ctx)

        // Sculpted fox cranium + tapered snout silhouette
        let skull = CGMutablePath()
        skull.move(to: CGPoint(x: -16, y: 1))
        skull.addCurve(to: CGPoint(x: 1, y: -16), control1: CGPoint(x: -18, y: -12), control2: CGPoint(x: -8, y: -18))
        skull.addCurve(to: CGPoint(x: 18, y: -3), control1: CGPoint(x: 11, y: -14), control2: CGPoint(x: 14, y: -8))
        skull.addQuadCurve(to: CGPoint(x: 28, y: 2), control: CGPoint(x: 24, y: -2))
        skull.addQuadCurve(to: CGPoint(x: 16, y: 11), control: CGPoint(x: 26, y: 8))
        skull.addCurve(to: CGPoint(x: -16, y: 1), control1: CGPoint(x: 4, y: 14), control2: CGPoint(x: -12, y: 12))
        skull.closeSubpath()

        ctx.saveGState()
        ctx.addPath(skull)
        ctx.clip()
        if let headGrad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: palette.headStops.map(\.cgColor) as CFArray,
            locations: [0, 1]
        ) {
            ctx.drawLinearGradient(headGrad, start: CGPoint(x: 0, y: -16), end: CGPoint(x: 12, y: 12), options: [])
        }
        ctx.restoreGState()

        // Feathered cream cheek fur ruffs
        let cheek = CGMutablePath()
        cheek.move(to: CGPoint(x: -14, y: 3))
        cheek.addQuadCurve(to: CGPoint(x: -2, y: 0), control: CGPoint(x: -8, y: -2))
        cheek.addQuadCurve(to: CGPoint(x: 27, y: 2.5), control: CGPoint(x: 11, y: -1))
        cheek.addQuadCurve(to: CGPoint(x: 11, y: 12), control: CGPoint(x: 22, y: 11))
        cheek.addQuadCurve(to: CGPoint(x: -9, y: 10), control: CGPoint(x: -1, y: 13))
        cheek.addQuadCurve(to: CGPoint(x: -14, y: 3), control: CGPoint(x: -15, y: 8))
        cheek.closeSubpath()
        ctx.setFillColor(palette.cheekCream.cgColor)
        ctx.addPath(cheek)
        ctx.fillPath()

        // Near ear
        drawFoxEar(at: CGPoint(x: -9, y: -11), rotation: -0.22 + earSweep, perk: fox.activity == .alert ? -0.14 : 0, darker: false, palette: palette, in: ctx)

        // Subtle kitsune spirit eye accent
        ctx.setStrokeColor(palette.eyeMarkColor.cgColor)
        ctx.setLineWidth(1.5)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 1.5, y: -3.5))
        ctx.addQuadCurve(to: CGPoint(x: -3.5, y: -6.5), control: CGPoint(x: -0.5, y: -5.5))
        ctx.strokePath()

        // Nose
        ctx.setFillColor(NSColor(red: 0.18, green: 0.10, blue: 0.08, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: 24.5, y: 0.5, width: 5.0, height: 3.8))

        // Rosy blush when petted or celebrating
        if fox.activity == .petted || fox.activity == .celebrating {
            ctx.setFillColor(NSColor(red: 1.0, green: 0.45, blue: 0.56, alpha: 0.52).cgColor)
            ctx.fillEllipse(in: CGRect(x: 1, y: 3, width: 8, height: 4.2))
        }

        // Expressive almond eyes
        if fox.activity == .petted || fox.activity == .celebrating {
            ctx.setStrokeColor(NSColor(red: 0.20, green: 0.11, blue: 0.09, alpha: 1).cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 3, y: -2.2))
            ctx.addQuadCurve(to: CGPoint(x: 11.5, y: -2.2), control: CGPoint(x: 7.2, y: -7.5))
            ctx.strokePath()
        } else if fox.isBlinking {
            ctx.setStrokeColor(NSColor(red: 0.20, green: 0.11, blue: 0.09, alpha: 1).cgColor)
            ctx.setLineWidth(1.9)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 3, y: -3))
            ctx.addQuadCurve(to: CGPoint(x: 11.5, y: -2.6), control: CGPoint(x: 7.2, y: -1.0))
            ctx.strokePath()
        } else {
            let eyeCenter = CGPoint(x: 7.4, y: -3.6)
            let w: CGFloat = fox.activity == .waking || fox.activity == .alert ? 7.6 : 7.0
            let h: CGFloat = fox.activity == .waking || fox.activity == .alert ? 6.2 : 5.4

            // Outer dark almond rim
            ctx.setFillColor(NSColor(red: 0.16, green: 0.09, blue: 0.07, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x - w * 0.5, y: eyeCenter.y - h * 0.5, width: w, height: h))

            // Iris + gaze tracking
            var glanceX: CGFloat = 0.7
            var glanceY: CGFloat = -0.4
            if let look = fox.lookTarget {
                let dx = (look.x - fox.position.x) * fox.facing / (120 * scale)
                let dy = (look.y - fox.position.y) / (120 * scale)
                glanceX = CGFloat(min(1.4, max(-1.3, dx)))
                glanceY = CGFloat(min(1.1, max(-1.3, dy)))
            }
            ctx.setFillColor(palette.irisColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x + glanceX * 0.45 - 2.3, y: eyeCenter.y + glanceY * 0.45 - 2.0, width: 4.6, height: 4.0))
            ctx.setFillColor(NSColor(red: 0.12, green: 0.07, blue: 0.06, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x + glanceX - 1.4, y: eyeCenter.y + glanceY - 1.5, width: 2.8, height: 3.0))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: eyeCenter.x + glanceX * 0.4 - 1.2, y: eyeCenter.y + glanceY * 0.4 - 1.4, width: 2.0, height: 2.0))
        }

        ctx.restoreGState()
    }

    private func drawTaperedFoxLeg(at origin: CGPoint, thighAngle: Double, isHind: Bool, darker: Bool, palette: FoxPalette, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.rotate(by: thighAngle)

        let limb = CGMutablePath()
        if isHind {
            limb.move(to: CGPoint(x: -5.5, y: -3))
            limb.addQuadCurve(to: CGPoint(x: 4.5, y: -1), control: CGPoint(x: 0, y: -5))
            limb.addQuadCurve(to: CGPoint(x: 1.5, y: 12), control: CGPoint(x: 5.5, y: 6))
            limb.addQuadCurve(to: CGPoint(x: -4.0, y: 12), control: CGPoint(x: -1.5, y: 13.5))
            limb.addQuadCurve(to: CGPoint(x: -5.5, y: -3), control: CGPoint(x: -7, y: 4))
        } else {
            limb.move(to: CGPoint(x: -4.2, y: -3))
            limb.addQuadCurve(to: CGPoint(x: 4.0, y: -2), control: CGPoint(x: 0, y: -4))
            limb.addQuadCurve(to: CGPoint(x: 2.5, y: 12), control: CGPoint(x: 3.8, y: 5))
            limb.addQuadCurve(to: CGPoint(x: -2.8, y: 12), control: CGPoint(x: 0, y: 13.5))
            limb.addQuadCurve(to: CGPoint(x: -4.2, y: -3), control: CGPoint(x: -4.5, y: 5))
        }
        limb.closeSubpath()

        let fur = darker ? palette.legDark : palette.legLight
        ctx.saveGState()
        ctx.addPath(limb)
        ctx.clip()
        ctx.setFillColor(fur.cgColor)
        ctx.fill(CGRect(x: -10, y: -6, width: 20, height: 22))
        // Ankle sock & sleek pointed paw
        ctx.setFillColor(palette.sockDark.cgColor)
        ctx.fill(CGRect(x: -6, y: 6.5, width: 14, height: 8))
        ctx.restoreGState()

        ctx.setFillColor(palette.sockDark.cgColor)
        ctx.fillEllipse(in: CGRect(x: -2.5, y: 9.8, width: 6.8, height: 4.0))
        ctx.restoreGState()
    }

    private func drawFoxEar(at point: CGPoint, rotation: Double, perk: Double, darker: Bool, palette: FoxPalette, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: point.x, y: point.y)
        ctx.rotate(by: rotation + perk)

        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: -7.5, y: 4.5))
        outer.addCurve(to: CGPoint(x: 0, y: -19), control1: CGPoint(x: -8.5, y: -6), control2: CGPoint(x: -3, y: -14))
        outer.addCurve(to: CGPoint(x: 7.5, y: 4.5), control1: CGPoint(x: 4, y: -14), control2: CGPoint(x: 8.5, y: -5))
        outer.closeSubpath()

        let base = darker ? palette.earDark : palette.earLight
        ctx.setFillColor(base.cgColor)
        ctx.addPath(outer)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(outer)
        ctx.clip()
        ctx.setFillColor(palette.sockDark.cgColor)
        ctx.fill(CGRect(x: -9, y: -20, width: 18, height: 7.5))
        ctx.restoreGState()

        if !darker {
            let inner = CGMutablePath()
            inner.move(to: CGPoint(x: -3.5, y: 2))
            inner.addQuadCurve(to: CGPoint(x: 0, y: -10), control: CGPoint(x: -3.5, y: -4))
            inner.addQuadCurve(to: CGPoint(x: 3.5, y: 2), control: CGPoint(x: 3.5, y: -4))
            inner.closeSubpath()
            ctx.setFillColor(palette.earInner.cgColor)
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
            let radius = 26 * scale * (0.9 + 0.1 * sin(lure.age * 7.0))
            if let gradient = CGGradient(
                colorsSpace: space,
                colors: [
                    NSColor(red: 1.0, green: 0.90, blue: 0.46, alpha: 0.85).cgColor,
                    NSColor(red: 0.65, green: 0.92, blue: 1.0, alpha: 0.26).cgColor,
                    NSColor(red: 0.40, green: 0.82, blue: 1.0, alpha: 0).cgColor,
                ] as CFArray,
                locations: [0, 0.42, 1]
            ) {
                ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                       endCenter: center, endRadius: radius, options: [])
            }

            // Fluttering translucent spirit firefly wings
            let flap = sin(lure.age * 28.0) * 0.35
            for sign in [-1.0, 1.0] {
                ctx.saveGState()
                ctx.translateBy(x: center.x, y: center.y)
                ctx.rotate(by: sign * (0.55 + flap))
                ctx.setFillColor(NSColor(red: 0.88, green: 0.97, blue: 1.0, alpha: 0.65).cgColor)
                ctx.fillEllipse(in: CGRect(x: -2.5 * scale, y: -9.5 * scale, width: 5.0 * scale, height: 8.5 * scale))
                ctx.restoreGState()
            }

            ctx.setFillColor(NSColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1).cgColor)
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
        case .asagi:
            ctx.setFillColor(NSColor(red: 0.84, green: 0.89, blue: 0.96, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[2], radius: halfWidth * 0.92, color: NSColor(red: 0.28, green: 0.40, blue: 0.64, alpha: 0.95), in: ctx)
            drawSpot(at: fish.spine[4], radius: halfWidth * 0.86, color: NSColor(red: 0.26, green: 0.37, blue: 0.60, alpha: 0.95), in: ctx)
            drawSpot(at: fish.spine[6], radius: halfWidth * 0.68, color: NSColor(red: 0.28, green: 0.40, blue: 0.64, alpha: 0.95), in: ctx)
            drawSpot(at: fish.spine[1], radius: halfWidth * 0.48, color: NSColor(red: 0.94, green: 0.31, blue: 0.20, alpha: 0.9), in: ctx)
        case .platinum:
            ctx.setFillColor(NSColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[2], radius: halfWidth * 0.95, color: NSColor(red: 0.82, green: 0.91, blue: 1.0, alpha: 0.72), in: ctx)
            drawSpot(at: fish.spine[5], radius: halfWidth * 0.78, color: NSColor(red: 0.86, green: 0.94, blue: 1.0, alpha: 0.65), in: ctx)
        case .tancho:
            ctx.setFillColor(NSColor(red: 0.99, green: 0.99, blue: 1.0, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            let crown = CGPoint(x: (fish.spine[0].x + fish.spine[1].x) * 0.5, y: (fish.spine[0].y + fish.spine[1].y) * 0.5)
            drawSpot(at: crown, radius: halfWidth * 0.52, color: NSColor(red: 0.90, green: 0.14, blue: 0.14, alpha: 1), in: ctx)
        case .ochiba:
            ctx.setFillColor(NSColor(red: 0.64, green: 0.73, blue: 0.82, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[2], radius: halfWidth * 0.95, color: NSColor(red: 0.78, green: 0.44, blue: 0.18, alpha: 0.95), in: ctx)
            drawSpot(at: fish.spine[5], radius: halfWidth * 0.88, color: NSColor(red: 0.74, green: 0.40, blue: 0.15, alpha: 0.95), in: ctx)
            drawSpot(at: fish.spine[7], radius: halfWidth * 0.55, color: NSColor(red: 0.78, green: 0.44, blue: 0.18, alpha: 0.95), in: ctx)
        case .shusui:
            ctx.setFillColor(NSColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            for idx in 1...6 {
                drawSpot(at: fish.spine[idx], radius: halfWidth * 0.42, color: NSColor(red: 0.24, green: 0.58, blue: 0.88, alpha: 0.92), in: ctx)
            }
            drawSpot(at: fish.spine[2], radius: halfWidth * 0.62, color: NSColor(red: 0.92, green: 0.26, blue: 0.16, alpha: 0.88), in: ctx)
            drawSpot(at: fish.spine[5], radius: halfWidth * 0.58, color: NSColor(red: 0.92, green: 0.26, blue: 0.16, alpha: 0.88), in: ctx)
        case .sanke:
            ctx.setFillColor(NSColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1).cgColor)
            ctx.fill(bodyPath.boundingBoxOfPath)
            drawSpot(at: fish.spine[1], radius: halfWidth * 0.84, color: NSColor(red: 0.96, green: 0.42, blue: 0.22, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[4], radius: halfWidth * 0.88, color: NSColor(red: 0.96, green: 0.42, blue: 0.22, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[3], radius: halfWidth * 0.36, color: NSColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 1), in: ctx)
            drawSpot(at: fish.spine[6], radius: halfWidth * 0.34, color: NSColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 1), in: ctx)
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
        case .kohaku, .showa, .tancho, .sanke:
            NSColor(red: 0.98, green: 0.98, blue: 1.0, alpha: alpha)
        case .yamabuki:
            NSColor(red: 1.0, green: 0.88, blue: 0.48, alpha: alpha)
        case .asagi, .shusui:
            NSColor(red: 0.72, green: 0.84, blue: 0.98, alpha: alpha)
        case .platinum:
            NSColor(red: 0.92, green: 0.96, blue: 1.0, alpha: alpha * 1.1)
        case .ochiba:
            NSColor(red: 0.92, green: 0.72, blue: 0.52, alpha: alpha)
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
            case .violet: NSColor(red: 0.72, green: 0.56, blue: 1.0, alpha: alpha)
            case .emerald: NSColor(red: 0.42, green: 0.92, blue: 0.74, alpha: alpha)
            case .amber: NSColor(red: 1.0, green: 0.76, blue: 0.34, alpha: alpha)
            case .rose: NSColor(red: 1.0, green: 0.58, blue: 0.74, alpha: alpha)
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
            case .petal:
                drawPetal(at: pos, size: sz, rotation: particle.age * 4.0 + Double(pos.x), alpha: alpha, in: ctx)
            case .glow:
                drawGlowOrb(at: pos, size: sz, alpha: alpha, in: ctx)
            case .ember:
                drawEmber(at: pos, size: sz, alpha: alpha, in: ctx)
            }
        }
    }

    private func drawPetal(at center: CGPoint, size: Double, rotation: Double, alpha: Double, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        let r = size * 0.55
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -r))
        path.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r * 0.9, y: 0))
        path.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -r * 0.9, y: 0))
        path.closeSubpath()
        ctx.setFillColor(NSColor(red: 1.0, green: 0.76, blue: 0.88, alpha: alpha * 0.90).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawGlowOrb(at center: CGPoint, size: Double, alpha: Double, in ctx: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(
            colorsSpace: space,
            colors: [
                NSColor(red: 0.65, green: 0.95, blue: 1.0, alpha: alpha * 0.95).cgColor,
                NSColor(red: 0.55, green: 0.65, blue: 1.0, alpha: alpha * 0.35).cgColor,
                NSColor(red: 0.45, green: 0.55, blue: 1.0, alpha: 0).cgColor,
            ] as CFArray,
            locations: [0, 0.45, 1]
        ) {
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: size * 0.95, options: [])
        }
    }

    private func drawEmber(at center: CGPoint, size: Double, alpha: Double, in ctx: CGContext) {
        let r = size * 0.55
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y - r * 1.15))
        path.addLine(to: CGPoint(x: center.x + r * 0.55, y: center.y))
        path.addLine(to: CGPoint(x: center.x, y: center.y + r * 1.15))
        path.addLine(to: CGPoint(x: center.x - r * 0.55, y: center.y))
        path.closeSubpath()
        ctx.setFillColor(NSColor(red: 1.0, green: 0.74, blue: 0.30, alpha: alpha * 0.92).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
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

    func drawStar(at center: CGPoint, size: Double, color: NSColor, in ctx: CGContext) {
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

    func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }
}
