import CoreGraphics
import Foundation

/// Settings for interactive bare-desktop click effects (issue #17).
/// Off by default so plain `AVPlayerLayer` stays zero-cost until enabled.
public struct InteractiveWallpaper: Codable, Equatable, Sendable {
    /// How the desktop reacts when the user clicks bare desktop.
    public enum Style: String, Codable, CaseIterable, Sendable {
        /// Expanding liquid refraction ring with subtle chromatic dispersion and specular crest.
        case ripple
        /// Soft expanding pulse of ambient light with a gentle lensing wake.
        case bloom
        /// Drifting burst of luminous particles and warm petal/ice sparks over a subtle micro-ripple.
        case sparks
        /// Interactive Kitsune / Spirit Fox that chases fireflies, gets petted, flips, wanders, and naps.
        case fox
        /// Interactive school of 3 articulated Koi fish that race to eat dropped treats and splash when poked.
        case koi
        /// Deep-sea bioluminescent jellyfish drifters with bell-pulse propulsion and flowing tentacles.
        case jellyfish
        /// Kaleidoscopic flutter of butterflies that perch on bloomed nectar flowers and scatter when tapped.
        case butterflies
        /// Sinuous celestial Sky Dragon that swoops after Spirit Pearls and surges with starlight mist.
        case dragon

        /// True for single-pass Metal fragment shader styles; false for desktop companion styles.
        public var usesMetalShader: Bool {
            switch self {
            case .ripple, .bloom, .sparks: true
            case .fox, .koi, .jellyfish, .butterflies, .dragon: false
            }
        }

        public var isCompanion: Bool { !usesMetalShader }

        public var title: String {
            switch self {
            case .ripple: "Ripple"
            case .bloom: "Bloom"
            case .sparks: "Sparks"
            case .fox: "Spirit Fox"
            case .koi: "Koi Pond"
            case .jellyfish: "Jellyfish"
            case .butterflies: "Butterflies"
            case .dragon: "Sky Dragon"
            }
        }

        /// What `variant` chooses between, in its order: a coat, an element or a set of colours.
        public var variantNames: [String] {
            switch self {
            case .fox: FoxCompanion.Coat.allCases.map { $0.rawValue.capitalized }
            case .dragon: DragonCompanion.Element.allCases.map { $0.rawValue.capitalized }
            case .koi: ["Classic", "Silver", "Autumn"]
            case .jellyfish: ["Moonlit", "Ember", "Lagoon"]
            case .butterflies: ["Morpho", "Luna", "Blossom"]
            case .ripple, .bloom, .sparks: []
            }
        }
    }

    public var isOn: Bool
    public var style: Style
    /// Intensity multiplier for displacement and light, clamped to `0.2...1.5` when applied.
    public var strength: Double
    /// Maximum reach of a click impulse in screen points, clamped to `140...600` when applied.
    public var size: Double
    /// Companions can be dragged and thrown, and notice the pointer.
    public var followsCursor: Bool
    /// Windows and the Dock are solid to companions.
    public var usesWindows: Bool
    /// Companions travel between monitors.
    public var roams: Bool
    /// Which coat or species to use everywhere; nil gives each monitor its own.
    public var variant: Int?

    public init(
        isOn: Bool = false,
        style: Style = .ripple,
        strength: Double = 0.8,
        size: Double = 320,
        followsCursor: Bool = true,
        usesWindows: Bool = true,
        roams: Bool = true,
        variant: Int? = nil
    ) {
        self.isOn = isOn
        self.style = style
        self.strength = strength
        self.size = size
        self.followsCursor = followsCursor
        self.usesWindows = usesWindows
        self.roams = roams
        self.variant = variant
    }

    public static let standard = InteractiveWallpaper()

    /// Switches to a style, or turns it off if it is the one running. A coat or colour the new
    /// style does not have goes back to one per monitor.
    public mutating func use(_ style: Style, on: Bool = true) {
        guard on else {
            if self.style == style { isOn = false }
            return
        }
        if self.style != style, let variant, !style.variantNames.indices.contains(variant) { self.variant = nil }
        self.style = style
        isOn = true
    }

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = InteractiveWallpaper.standard
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? standard.isOn
        style = try values.decodeIfPresent(Style.self, forKey: .style) ?? standard.style
        strength = try values.decodeIfPresent(Double.self, forKey: .strength) ?? standard.strength
        size = try values.decodeIfPresent(Double.self, forKey: .size) ?? standard.size
        followsCursor = try values.decodeIfPresent(Bool.self, forKey: .followsCursor) ?? standard.followsCursor
        usesWindows = try values.decodeIfPresent(Bool.self, forKey: .usesWindows) ?? standard.usesWindows
        roams = try values.decodeIfPresent(Bool.self, forKey: .roams) ?? standard.roams
        variant = try values.decodeIfPresent(Int.self, forKey: .variant)
    }

    /// Converts an AppKit global screen point (origin at primary screen's bottom-left, Y up)
    /// into Quartz global display coordinates (origin at primary display's top-left, Y down).
    public static func quartzPoint(fromAppKit point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}

/// One active click impulse in target drawable pixels (top-left origin).
public struct InteractiveImpulse: Equatable, Sendable {
    public var center: CGPoint
    public var age: Double
    public var strength: Double

    public init(center: CGPoint, age: Double = 0, strength: Double = 1.0) {
        self.center = center
        self.age = age
        self.strength = strength
    }
}

/// Per-display shader parameters produced by `InteractiveSimulation` and consumed by `FrameRenderer`.
public struct InteractiveEffect: Equatable, Sendable {
    public static let maxImpulses = 6

    public var impulses: [InteractiveImpulse]
    public var style: InteractiveWallpaper.Style
    public var maxRadius: Double
    public var duration: Double
    public var scale: Double

    public init(
        impulses: [InteractiveImpulse] = [],
        style: InteractiveWallpaper.Style = .ripple,
        maxRadius: Double = 0,
        duration: Double = 1.35,
        scale: Double = 1
    ) {
        self.impulses = impulses
        self.style = style
        self.maxRadius = maxRadius
        self.duration = duration
        self.scale = scale
    }

    public static let none = InteractiveEffect()
    public var isEmpty: Bool { impulses.isEmpty }
}

/// Evolves active click impulses for one display at display-link cadence.
public struct InteractiveSimulation: Equatable, Sendable {
    public private(set) var impulses: [InteractiveImpulse] = []

    public init() {}

    public var hasActiveImpulses: Bool { !impulses.isEmpty }

    public static func duration(for style: InteractiveWallpaper.Style) -> Double {
        switch style {
        case .ripple, .fox, .koi, .jellyfish, .butterflies, .dragon: 1.35
        case .bloom: 1.25
        case .sparks: 1.50
        }
    }

    public mutating func trigger(at pixelPoint: CGPoint, strength: Double = 1.0) {
        impulses.append(InteractiveImpulse(center: pixelPoint, age: 0, strength: min(1.5, max(0, strength))))
        if impulses.count > InteractiveEffect.maxImpulses {
            impulses.removeFirst(impulses.count - InteractiveEffect.maxImpulses)
        }
    }

    public mutating func step(dt: Double, settings: InteractiveWallpaper, scale: CGFloat) -> InteractiveEffect {
        let step = min(max(dt, 0), 0.1)
        let lifetime = Self.duration(for: settings.style)
        for index in impulses.indices {
            impulses[index].age += step
        }
        impulses.removeAll { $0.age >= lifetime }
        guard !impulses.isEmpty else { return .none }

        let appliedStrength = min(1.5, max(0.2, settings.strength))
        let scaledImpulses = impulses.map { impulse in
            InteractiveImpulse(center: impulse.center, age: impulse.age, strength: impulse.strength * appliedStrength)
        }
        let appliedScale = Double(max(scale, 1))
        let maxRadius = min(600, max(140, settings.size)) * appliedScale
        return InteractiveEffect(
            impulses: scaledImpulses,
            style: settings.style,
            maxRadius: maxRadius,
            duration: lifetime,
            scale: appliedScale
        )
    }

    public mutating func clear() {
        impulses.removeAll()
    }
}
