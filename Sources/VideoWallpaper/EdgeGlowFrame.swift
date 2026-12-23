import QuartzCore
import WallpaperCore

/// The glow of one monitor: a thin strip along each edge, brightest at the very edge. Core
/// Animation moves it, so the app itself does no work while it shows, and only the strips are
/// redrawn, not the screen.
@MainActor
final class EdgeGlowFrame {
    enum Side: CaseIterable { case top, right, bottom, left }

    static let fadeTime: TimeInterval = 0.4
    /// How long the blue takes to move on by one wave.
    private static let driftTime: TimeInterval = 9
    private static let beatTime: TimeInterval = 1.3

    /// Fades in and out; the strips' own container pulses inside it.
    let layer = CALayer()
    private let pulse = CALayer()
    private let strips = Side.allCases.map { side in
        let strip = CAGradientLayer(), fade = CAGradientLayer()
        (strip.startPoint, strip.endPoint) = side.along
        (fade.startPoint, fade.endPoint) = side.inward
        fade.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0.25)]
        strip.mask = fade
        return (side: side, strip: strip, fade: fade)
    }
    /// What the layers were set up for, so repeated events do not restart a movement.
    private var applied = (look: EdgeGlow.Look.calm, drifts: false, pulses: false)

    init() {
        layer.opacity = 0
        layer.addSublayer(pulse)
        for item in strips { pulse.addSublayer(item.strip) }
    }

    func layOut(in bounds: CGRect, thickness: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = bounds
        pulse.frame = bounds
        for item in strips {
            item.strip.frame = item.side.frame(in: bounds, thickness: thickness)
            item.fade.frame = item.strip.bounds
        }
        CATransaction.commit()
    }

    /// `isStill` replaces the pulse with a steady glow (Reduce Motion); `savesPower` stops only the
    /// drift, which runs for hours, and keeps the short-lived pulses.
    func show(_ look: EdgeGlow.Look, isStill: Bool, savesPower: Bool) {
        let next = (look: look, drifts: look.status == .running && !isStill && !savesPower,
                    pulses: look.pulses && !isStill)
        if look.status != .calm, next != applied { apply(next.look, drifts: next.drifts, pulses: next.pulses) }
        applied = next
        // Calm keeps the last color while it fades out.
        fade(to: look.status == .calm ? 0 : 1)
    }

    private func apply(_ look: EdgeGlow.Look, drifts: Bool, pulses: Bool) {
        let (dark, bright) = look.status.colors
        CATransaction.begin()
        // From one color to the next, but not while still invisible
        CATransaction.setDisableActions(layer.opacity == 0)
        CATransaction.setAnimationDuration(Self.fadeTime)
        for (_, strip, _) in strips {
            strip.colors = [dark, bright, dark, bright, dark]
            // One wave per edge, starting and ending dark, so the corners match. The wave before it
            // waits outside the strip and moves in.
            strip.locations = [-1, -0.5, 0, 0.5, 1]
            strip.removeAnimation(forKey: "drift")
            guard drifts else { continue }
            let drift = CABasicAnimation(keyPath: "locations")
            drift.fromValue = [-1, -0.5, 0, 0.5, 1]
            drift.toValue = [0, 0.5, 1, 1.5, 2]
            drift.duration = Self.driftTime
            drift.repeatCount = .infinity
            drift.isRemovedOnCompletion = false
            drift.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20)
            strip.add(drift, forKey: "drift")
        }
        pulse.removeAnimation(forKey: "pulse")
        if pulses {
            let beat = CABasicAnimation(keyPath: "opacity")
            beat.fromValue = 1
            beat.toValue = 0.35
            beat.duration = Self.beatTime / 2
            beat.autoreverses = true
            beat.repeatCount = .infinity
            beat.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            beat.isRemovedOnCompletion = false
            beat.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 60, preferred: 30)
            pulse.add(beat, forKey: "pulse")
        }
        CATransaction.commit()
    }

    /// Explicit, because a layer that was just added does not animate by itself.
    private func fade(to opacity: Float) {
        guard layer.opacity != opacity else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue = opacity
        fade.duration = Self.fadeTime
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = opacity
        CATransaction.commit()
        layer.add(fade, forKey: "fade")
    }
}

extension EdgeGlowFrame.Side {
    /// Clockwise around the screen. Layer coordinates start at the bottom left.
    fileprivate var along: (CGPoint, CGPoint) {
        switch self {
        case .top: (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        case .right: (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        case .bottom: (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5))
        case .left: (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
        }
    }

    /// From the edge of the screen toward its middle.
    fileprivate var inward: (CGPoint, CGPoint) {
        switch self {
        case .top: (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        case .right: (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5))
        case .bottom: (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
        case .left: (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        }
    }

    fileprivate func frame(in bounds: CGRect, thickness: Double) -> CGRect {
        let edge: CGRectEdge = switch self {
        case .top: .maxYEdge
        case .right: .maxXEdge
        case .bottom: .minYEdge
        case .left: .minXEdge
        }
        return bounds.divided(atDistance: thickness, from: edge).slice
    }
}

extension EdgeGlow.Status {
    /// The two ends of the gradient; the bright one also stands for the status in the interface.
    var colors: (dark: CGColor, bright: CGColor) {
        switch self {
        case .calm: (.clear, .clear)
        case .running: (CGColor(srgbRed: 0.10, green: 0.25, blue: 0.85, alpha: 0.75),
                        CGColor(srgbRed: 0.35, green: 0.75, blue: 1.00, alpha: 1))
        case .attention: (CGColor(srgbRed: 1.00, green: 0.50, blue: 0.05, alpha: 1),
                          CGColor(srgbRed: 1.00, green: 0.75, blue: 0.20, alpha: 1))
        case .failed: (CGColor(srgbRed: 0.75, green: 0.05, blue: 0.10, alpha: 1),
                       CGColor(srgbRed: 1.00, green: 0.25, blue: 0.25, alpha: 1))
        }
    }
}
