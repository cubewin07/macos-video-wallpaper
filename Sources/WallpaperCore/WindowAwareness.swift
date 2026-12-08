import CoreGraphics
import Foundation

/// Settings for window-aware desktop wallpaper effects (issue #12).
/// Off by default so plain `AVPlayerLayer` stays zero-cost until enabled.
public struct WindowAwareness: Codable, Equatable, Sendable {
    /// How the desktop reacts to the focused window.
    public enum Style: String, Codable, CaseIterable, Sendable {
        /// Cinema depth-of-field: blurs, dims and desaturates the surrounding desktop while
        /// framing the active window with a soft ambient glow.
        case backdrop
        /// Frosted halo: keeps the outer desktop crisp and casts a wide blur/dim halo behind
        /// and around the active window.
        case halo
    }

    public enum Preset: String, CaseIterable, Sendable {
        case subtle
        case balanced
        case dramatic
        case custom
    }

    public var isOn: Bool
    public var style: Style
    /// Blur radius in screen points, clamped to `0...24`.
    public var blur: Double
    /// How much darker the blurred region gets, clamped to `0...0.85`.
    public var dimming: Double
    /// Soft luminous rim around the active window in `.backdrop` style, clamped to `0...0.8`.
    public var glow: Double
    /// Strength of the brightness bloom and subtle zoom on uncovered regions, clamped to `0...1`.
    public var reveal: Double

    public init(
        isOn: Bool = false,
        style: Style = .backdrop,
        blur: Double = 14,
        dimming: Double = 0.50,
        glow: Double = 0.30,
        reveal: Double = 0.75
    ) {
        self.isOn = isOn
        self.style = style
        self.blur = blur
        self.dimming = dimming
        self.glow = glow
        self.reveal = reveal
    }

    public static let standard = WindowAwareness()

    public var preset: Preset {
        for candidate in [Preset.subtle, .balanced, .dramatic] {
            let values = Self.values(for: candidate)
            if abs(blur - values.blur) < 0.1
                && abs(dimming - values.dimming) < 0.01
                && abs(glow - values.glow) < 0.01
                && abs(reveal - values.reveal) < 0.01 {
                return candidate
            }
        }
        return .custom
    }

    public mutating func apply(_ preset: Preset) {
        guard preset != .custom else { return }
        let values = Self.values(for: preset)
        blur = values.blur
        dimming = values.dimming
        glow = values.glow
        reveal = values.reveal
    }

    public static func values(for preset: Preset) -> (blur: Double, dimming: Double, glow: Double, reveal: Double) {
        switch preset {
        case .subtle: (blur: 8, dimming: 0.30, glow: 0.14, reveal: 0.50)
        case .balanced, .custom: (blur: 14, dimming: 0.50, glow: 0.30, reveal: 0.75)
        case .dramatic: (blur: 22, dimming: 0.72, glow: 0.50, reveal: 1.0)
        }
    }

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = WindowAwareness.standard
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? standard.isOn
        style = try values.decodeIfPresent(Style.self, forKey: .style) ?? standard.style
        blur = try values.decodeIfPresent(Double.self, forKey: .blur) ?? standard.blur
        dimming = try values.decodeIfPresent(Double.self, forKey: .dimming) ?? standard.dimming
        glow = try values.decodeIfPresent(Double.self, forKey: .glow) ?? standard.glow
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
    public var focusGlow: Double
    public var style: WindowAwareness.Style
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
        focusGlow: Double = 0,
        style: WindowAwareness.Style = .backdrop,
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
        self.focusGlow = focusGlow
        self.style = style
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
    public static let backdropFeatherPoints: Double = 80
    public static let haloFeatherPoints: Double = 110
    public static let maxRevealZoom: Double = 0.035
    public static let maxOpenZoom: Double = 0.02
    public static let maxRevealLift: Double = 0.28

    private var previousSnapshot: WindowSnapshot?
    private var lastSpaceGeneration: Int?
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
    /// Normalized display coordinates (`0...1`) so resolution/scale changes never go stale.
    private var normalizedAnchor = CGPoint(x: 0.5, y: 0.5)
    private var targetNormalizedAnchor = CGPoint(x: 0.5, y: 0.5)

    public init() {}

    /// Updates targets from a new window snapshot and focused window on this display.
    /// Changing `spaceGeneration` (e.g. on Space switch or resume from lock) refreshes the
    /// baseline snapshot without triggering a spurious uncover reveal pulse.
    public mutating func update(
        snapshot: WindowSnapshot,
        focusedWindow: WindowInfo?,
        displayBounds: CGRect,
        scale: CGFloat,
        settings: WindowAwareness,
        spaceGeneration: Int = 0
    ) {
        self.scale = scale
        displayPixelSize = CGSize(width: displayBounds.width * scale, height: displayBounds.height * scale)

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
        if let previousSnapshot, lastSpaceGeneration == spaceGeneration {
            let uncovered = snapshot.newlyUncovered(from: previousSnapshot, on: displayBounds)
            if uncovered.fraction >= Self.minUncoverFraction, settings.reveal > 0,
               displayBounds.width > 0, displayBounds.height > 0 {
                revealRect = WindowAwareness.localPixelRect(uncovered.bounds, on: displayBounds, scale: scale)
                revealEnergy = max(revealEnergy, min(1, uncovered.fraction / 0.20))
                targetNormalizedAnchor = CGPoint(
                    x: min(1, max(0, (uncovered.center.x - displayBounds.minX) / displayBounds.width)),
                    y: min(1, max(0, (uncovered.center.y - displayBounds.minY) / displayBounds.height))
                )
            }
        }
        previousSnapshot = snapshot
        lastSpaceGeneration = spaceGeneration
    }

    /// Advances animations by `dt` seconds and returns the `WindowEffect` for this frame.
    public mutating func step(dt: Double, settings: WindowAwareness, allowZoom: Bool = true) -> WindowEffect {
        let clampedDT = min(0.1, max(0, dt))
        func alpha(_ tau: Double) -> Double {
            clampedDT > 0 ? 1 - exp(-clampedDT / tau) : 0
        }

        focusStrength += (targetFocusStrength - focusStrength) * alpha(0.16)
        if abs(targetFocusStrength - focusStrength) < 0.002 { focusStrength = targetFocusStrength }

        let rectAlpha = alpha(0.09)
        currentFocusRect = lerp(currentFocusRect, targetFocusRect, t: rectAlpha)
        if rectDistance(currentFocusRect, targetFocusRect) < 0.5 { currentFocusRect = targetFocusRect }

        revealEnergy *= (1 - alpha(0.85))
        if revealEnergy < 0.002 {
            revealEnergy = 0
            targetNormalizedAnchor = CGPoint(x: 0.5, y: 0.5)
        }
        revealStrength += (revealEnergy - revealStrength) * alpha(0.10)
        if abs(revealEnergy - revealStrength) < 0.002 { revealStrength = revealEnergy }

        let revealClamped = min(1, max(0, settings.reveal))
        let desiredZoom = allowZoom
            ? 1 + (Self.maxOpenZoom * openFraction + Self.maxRevealZoom * revealStrength) * revealClamped
            : 1
        targetZoom = desiredZoom
        zoom += (desiredZoom - zoom) * alpha(0.24)
        if abs(desiredZoom - zoom) < 0.0002 { zoom = desiredZoom }

        let anchorAlpha = alpha(0.28)
        normalizedAnchor = CGPoint(
            x: normalizedAnchor.x + (targetNormalizedAnchor.x - normalizedAnchor.x) * anchorAlpha,
            y: normalizedAnchor.y + (targetNormalizedAnchor.y - normalizedAnchor.y) * anchorAlpha
        )
        if abs(targetNormalizedAnchor.x - normalizedAnchor.x) < 0.001
            && abs(targetNormalizedAnchor.y - normalizedAnchor.y) < 0.001 {
            normalizedAnchor = targetNormalizedAnchor
        }

        return makeEffect(settings: settings)
    }

    /// Immediately settles all transitions to their targets (used when paused so focus/slider changes
    /// still show up right away on the frozen frame).
    public mutating func snap(settings: WindowAwareness, allowZoom: Bool = true) -> WindowEffect {
        focusStrength = targetFocusStrength
        currentFocusRect = targetFocusRect
        revealStrength = revealEnergy
        if revealEnergy == 0 { targetNormalizedAnchor = CGPoint(x: 0.5, y: 0.5) }
        let revealClamped = min(1, max(0, settings.reveal))
        targetZoom = allowZoom
            ? 1 + (Self.maxOpenZoom * openFraction + Self.maxRevealZoom * revealStrength) * revealClamped
            : 1
        zoom = targetZoom
        normalizedAnchor = targetNormalizedAnchor
        return makeEffect(settings: settings)
    }

    /// True once all transitions have reached their targets and no pulse remains.
    public var isSettled: Bool {
        focusStrength == targetFocusStrength
            && rectDistance(currentFocusRect, targetFocusRect) < 0.5
            && revealEnergy == 0
            && revealStrength == 0
            && abs(targetZoom - zoom) < 0.0002
            && abs(targetNormalizedAnchor.x - normalizedAnchor.x) < 0.001
            && abs(targetNormalizedAnchor.y - normalizedAnchor.y) < 0.001
    }

    private func makeEffect(settings: WindowAwareness) -> WindowEffect {
        let clampedBlur = min(24, max(0, settings.blur)) * Double(scale)
        let clampedDim = min(0.85, max(0, settings.dimming))
        let clampedGlow = min(0.8, max(0, settings.glow))
        let revealClamped = min(1, max(0, settings.reveal))
        let featherPoints = settings.style == .backdrop ? Self.backdropFeatherPoints : Self.haloFeatherPoints
        let anchorPixels = CGPoint(
            x: normalizedAnchor.x * displayPixelSize.width,
            y: normalizedAnchor.y * displayPixelSize.height
        )

        return WindowEffect(
            focusRect: currentFocusRect,
            focusStrength: focusStrength,
            focusBlur: clampedBlur,
            focusDim: clampedDim,
            focusFeather: featherPoints * Double(scale),
            focusGlow: clampedGlow,
            style: settings.style,
            revealRect: revealRect,
            revealStrength: revealStrength,
            revealLift: Self.maxRevealLift * revealClamped,
            zoom: zoom,
            zoomAnchor: anchorPixels
        )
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
