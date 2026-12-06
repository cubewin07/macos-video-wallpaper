import CoreGraphics
import Foundation

/// Settings for window-aware desktop wallpaper effects (issue #12).
/// Off by default so plain `AVPlayerLayer` stays zero-cost until enabled.
public struct WindowAwareness: Codable, Equatable, Sendable {
    public var isOn: Bool
    /// Blur radius behind the focused window in screen points, clamped to `0...14`.
    public var blur: Double
    /// How much darker the desktop gets behind the focused window, clamped to `0...0.6`.
    public var dimming: Double
    /// Strength of the subtle zoom and brightness reveal on uncovered regions, clamped to `0...1`.
    public var reveal: Double

    public init(isOn: Bool = false, blur: Double = 6, dimming: Double = 0.25, reveal: Double = 0.5) {
        self.isOn = isOn
        self.blur = blur
        self.dimming = dimming
        self.reveal = reveal
    }

    public static let standard = WindowAwareness()

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = WindowAwareness.standard
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? standard.isOn
        blur = try values.decodeIfPresent(Double.self, forKey: .blur) ?? standard.blur
        dimming = try values.decodeIfPresent(Double.self, forKey: .dimming) ?? standard.dimming
        reveal = try values.decodeIfPresent(Double.self, forKey: .reveal) ?? standard.reveal
    }

    /// Converts a rectangle in Quartz global display coordinates (top-left origin) into
    /// display-local top-left drawable pixels.
    public static func localPixelRect(_ globalRect: CGRect, on displayBounds: CGRect, scale: CGFloat) -> CGRect {
        CGRect(
            x: (globalRect.minX - displayBounds.minX) * scale,
            y: (globalRect.minY - displayBounds.minY) * scale,
            width: globalRect.width * scale,
            height: globalRect.height * scale
        )
    }

    /// Converts a point in Quartz global display coordinates (top-left origin) into
    /// display-local top-left drawable pixels.
    public static func localPixelPoint(_ globalPoint: CGPoint, on displayBounds: CGRect, scale: CGFloat) -> CGPoint {
        CGPoint(
            x: (globalPoint.x - displayBounds.minX) * scale,
            y: (globalPoint.y - displayBounds.minY) * scale
        )
    }
}

/// Per-display shader parameters produced by `WindowReaction` and consumed by `FrameRenderer`.
/// All coordinates and sizes are in target drawable pixels with top-left origin.
public struct WindowEffect: Equatable, Sendable {
    public var focusRect: CGRect
    public var focusStrength: Double
    public var focusBlur: Double
    public var focusDim: Double
    public var focusFeather: Double
    public var revealRect: CGRect
    public var revealStrength: Double
    public var revealLift: Double
    public var zoom: Double
    public var zoomAnchor: CGPoint

    public init(
        focusRect: CGRect = .zero,
        focusStrength: Double = 0,
        focusBlur: Double = 0,
        focusDim: Double = 0,
        focusFeather: Double = 0,
        revealRect: CGRect = .zero,
        revealStrength: Double = 0,
        revealLift: Double = 0,
        zoom: Double = 1,
        zoomAnchor: CGPoint = .zero
    ) {
        self.focusRect = focusRect
        self.focusStrength = focusStrength
        self.focusBlur = focusBlur
        self.focusDim = focusDim
        self.focusFeather = focusFeather
        self.revealRect = revealRect
        self.revealStrength = revealStrength
        self.revealLift = revealLift
        self.zoom = zoom
        self.zoomAnchor = zoomAnchor
    }

    public static let none = WindowEffect()

    public var isNeutral: Bool {
        focusStrength < 0.001 && revealStrength < 0.001 && abs(zoom - 1) < 0.0001
    }
}

/// Smooth per-display state machine turning window snapshots into animated `WindowEffect` frames.
public struct WindowReaction: Sendable {
    public static let minUncoverFraction: Double = 0.03
    public static let featherPoints: Double = 48
    public static let maxRevealZoom: Double = 0.02
    public static let maxOpenZoom: Double = 0.015
    public static let maxRevealLift: Double = 0.08

    private var previousSnapshot: WindowSnapshot?
    private var scale: CGFloat = 1
    private var displayPixelSize: CGSize = .zero

    private var currentFocusRect: CGRect = .zero
    private var targetFocusRect: CGRect = .zero
    private var focusStrength: Double = 0
    private var targetFocusStrength: Double = 0

    private var revealRect: CGRect = .zero
    private var revealEnergy: Double = 0
    private var revealStrength: Double = 0

    private var openFraction: Double = 1
    private var zoom: Double = 1
    private var targetZoom: Double = 1
    private var zoomAnchor: CGPoint = .zero
    private var targetZoomAnchor: CGPoint = .zero
    private var initializedAnchor = false

    public init() {}

    /// Updates targets from a new window snapshot and focused window on this display.
    public mutating func update(
        snapshot: WindowSnapshot,
        focusedWindow: WindowInfo?,
        displayBounds: CGRect,
        scale: CGFloat,
        settings: WindowAwareness
    ) {
        self.scale = scale
        displayPixelSize = CGSize(width: displayBounds.width * scale, height: displayBounds.height * scale)
        if !initializedAnchor {
            let center = CGPoint(x: displayPixelSize.width / 2, y: displayPixelSize.height / 2)
            zoomAnchor = center
            targetZoomAnchor = center
            initializedAnchor = true
        }

        if let focusedWindow, focusedWindow.bounds.intersects(displayBounds) {
            targetFocusRect = WindowAwareness.localPixelRect(focusedWindow.bounds, on: displayBounds, scale: scale)
            targetFocusStrength = 1
            // If fading in from zero, snap rect immediately rather than sliding from a stale position.
            if focusStrength < 0.01 {
                currentFocusRect = targetFocusRect
            }
        } else {
            targetFocusStrength = 0
        }

        openFraction = 1 - snapshot.coverage(of: displayBounds)
        if let previousSnapshot {
            let uncovered = snapshot.newlyUncovered(from: previousSnapshot, on: displayBounds)
            if uncovered.fraction >= Self.minUncoverFraction, settings.reveal > 0 {
                revealRect = WindowAwareness.localPixelRect(uncovered.bounds, on: displayBounds, scale: scale)
                revealEnergy = max(revealEnergy, min(1, uncovered.fraction / 0.25))
                targetZoomAnchor = WindowAwareness.localPixelPoint(uncovered.center, on: displayBounds, scale: scale)
            }
        }
        previousSnapshot = snapshot
    }

    /// Advances animations by `dt` seconds and returns the `WindowEffect` for this frame.
    public mutating func step(dt: Double, settings: WindowAwareness) -> WindowEffect {
        let clampedDT = min(0.1, max(0, dt))
        func alpha(_ tau: Double) -> Double {
            clampedDT > 0 ? 1 - exp(-clampedDT / tau) : 0
        }

        focusStrength += (targetFocusStrength - focusStrength) * alpha(0.14)
        if abs(targetFocusStrength - focusStrength) < 0.002 { focusStrength = targetFocusStrength }

        let rectAlpha = alpha(0.08)
        currentFocusRect = lerp(currentFocusRect, targetFocusRect, t: rectAlpha)
        if rectDistance(currentFocusRect, targetFocusRect) < 0.5 { currentFocusRect = targetFocusRect }

        revealEnergy *= (1 - alpha(0.75))
        if revealEnergy < 0.002 { revealEnergy = 0 }
        revealStrength += (revealEnergy - revealStrength) * alpha(0.10)
        if abs(revealEnergy - revealStrength) < 0.002 { revealStrength = revealEnergy }

        let revealClamped = min(1, max(0, settings.reveal))
        let desiredZoom = 1 + (Self.maxOpenZoom * openFraction + Self.maxRevealZoom * revealStrength) * revealClamped
        targetZoom = desiredZoom
        zoom += (desiredZoom - zoom) * alpha(0.22)
        if abs(desiredZoom - zoom) < 0.0002 { zoom = desiredZoom }

        let anchorAlpha = alpha(0.22)
        zoomAnchor = CGPoint(
            x: zoomAnchor.x + (targetZoomAnchor.x - zoomAnchor.x) * anchorAlpha,
            y: zoomAnchor.y + (targetZoomAnchor.y - zoomAnchor.y) * anchorAlpha
        )
        if abs(targetZoomAnchor.x - zoomAnchor.x) < 0.5 && abs(targetZoomAnchor.y - zoomAnchor.y) < 0.5 {
            zoomAnchor = targetZoomAnchor
        }

        let clampedBlur = min(14, max(0, settings.blur)) * Double(scale)
        let clampedDim = min(0.6, max(0, settings.dimming))
        let feather = Self.featherPoints * Double(scale)

        return WindowEffect(
            focusRect: currentFocusRect,
            focusStrength: focusStrength,
            focusBlur: clampedBlur,
            focusDim: clampedDim,
            focusFeather: feather,
            revealRect: revealRect,
            revealStrength: revealStrength,
            revealLift: Self.maxRevealLift * revealClamped,
            zoom: zoom,
            zoomAnchor: zoomAnchor
        )
    }

    /// True once all transitions have reached their targets and no pulse remains.
    public var isSettled: Bool {
        focusStrength == targetFocusStrength
            && rectDistance(currentFocusRect, targetFocusRect) < 0.5
            && revealEnergy == 0
            && revealStrength == 0
            && abs(targetZoom - zoom) < 0.0002
            && abs(targetZoomAnchor.x - zoomAnchor.x) < 0.5
            && abs(targetZoomAnchor.y - zoomAnchor.y) < 0.5
    }

    private func lerp(_ a: CGRect, _ b: CGRect, t: Double) -> CGRect {
        CGRect(
            x: a.origin.x + (b.origin.x - a.origin.x) * t,
            y: a.origin.y + (b.origin.y - a.origin.y) * t,
            width: a.size.width + (b.size.width - a.size.width) * t,
            height: a.size.height + (b.size.height - a.size.height) * t
        )
    }

    private func rectDistance(_ a: CGRect, _ b: CGRect) -> Double {
        max(
            abs(a.minX - b.minX),
            abs(a.minY - b.minY),
            abs(a.width - b.width),
            abs(a.height - b.height)
        )
    }
}
