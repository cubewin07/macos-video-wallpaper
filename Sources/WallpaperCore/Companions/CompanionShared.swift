import CoreGraphics
import Foundation

/// Expanding click/splash/landing ring shared by desktop companions (#17).
public struct CompanionRipple: Equatable, Sendable {
    public enum Tint: String, Equatable, Sendable {
        case gold
        case cyan
        case pink
        case water
        case violet
        case emerald
        case amber
        case rose
    }

    public var center: CGPoint
    public var age: Double
    public var duration: Double
    public var maxRadius: Double
    public var tint: Tint

    public init(center: CGPoint, age: Double = 0, duration: Double = 0.85, maxRadius: Double = 90, tint: Tint = .gold) {
        self.center = center
        self.age = age
        self.duration = duration
        self.maxRadius = maxRadius
        self.tint = tint
    }
}

/// Particle emitted during companion interactions (hearts, stars, splashes, bubbles, sleep Zzz).
public struct CompanionParticle: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case heart
        case star
        case sparkle
        case dust
        case bubble
        case droplet
        case zzz
        case alert
        case petal
        case glow
        case ember
    }

    public var position: CGPoint
    public var velocity: CGPoint
    public var age: Double
    public var duration: Double
    public var size: Double
    public var kind: Kind

    public init(position: CGPoint, velocity: CGPoint = .zero, age: Double = 0,
                duration: Double = 0.9, size: Double = 10, kind: Kind) {
        self.position = position
        self.velocity = velocity
        self.age = age
        self.duration = duration
        self.size = size
        self.kind = kind
    }
}
