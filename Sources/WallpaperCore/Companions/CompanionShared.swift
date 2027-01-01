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
    /// How hard the wavefront shoves what it passes, points per second squared; 0 is only a sight.
    public var push: Double

    public init(center: CGPoint, age: Double = 0, duration: Double = 0.85, maxRadius: Double = 90, tint: Tint = .gold,
                push: Double = 0) {
        self.center = center
        self.age = age
        self.duration = duration
        self.maxRadius = maxRadius
        self.tint = tint
        self.push = push
    }
}

extension CompanionRipple {
    /// The wavefront's radius now: fast at first, then easing out.
    public var radius: Double {
        maxRadius * (1 - pow(1 - min(1, max(0, age / max(0.01, duration))), 2.2))
    }

    /// The velocity a body at `point` gains in `dt` while the wavefront passes it.
    func shove(at point: CGPoint, dt: Double) -> CGPoint {
        guard push > 0 else { return .zero }
        let dx = point.x - center.x, dy = point.y - center.y
        let distance = hypot(dx, dy)
        let near = 1 - abs(distance - radius) / 26
        guard distance > 4, near > 0 else { return .zero }
        let strength = push * near * max(0, 1 - age / max(0.01, duration)) * dt
        return CGPoint(x: dx / distance * strength, y: dy / distance * strength)
    }
}

extension [CompanionRipple] {
    func shove(at point: CGPoint, dt: Double) -> CGPoint {
        reduce(.zero) { total, ripple in
            let shove = ripple.shove(at: point, dt: dt)
            return CGPoint(x: total.x + shove.x, y: total.y + shove.y)
        }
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

extension CompanionParticle {
    /// Ages and moves a particle. Drag pulls its velocity toward `flow` (the surrounding air or
    /// water) by the same share per second at any frame rate.
    public mutating func advance(dt: Double, drag: Double = 0, gravity: Double = 0, flow: CGPoint = .zero) {
        age += dt
        position.x += velocity.x * dt
        position.y += velocity.y * dt
        if drag > 0 {
            let keep = exp(-drag * dt)
            velocity.x = flow.x + (velocity.x - flow.x) * keep
            velocity.y = flow.y + (velocity.y - flow.y) * keep
        }
        velocity.y += gravity * dt
    }
}

/// What the stage can do with any companion.
public protocol DesktopCompanion: Sendable {
    mutating func step(dt: Double, world: CompanionWorld, settings: InteractiveWallpaper)
    mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper)
    /// Where each creature is, for sending a click to the nearest one.
    var creaturePositions: [CGPoint] { get }
    /// Moves everything, to place a companion built for a screen at the origin onto its screen.
    mutating func translate(by offset: CGPoint)
    /// The creature under `point`, if one can be picked up there.
    func grabbable(at point: CGPoint, scale: Double) -> Int?
    var hold: CompanionHold? { get set }
    /// Lets go of the held creature with the hand's velocity.
    mutating func release(velocity: CGPoint)
    /// The round parts toys run into.
    func bodies(scale: Double) -> [CompanionBody]
    /// A toy ran into creature `number` and changed its velocity by `change`.
    mutating func bump(_ number: Int, by change: CGPoint, scale: Double)
}

extension DesktopCompanion {
    public mutating func grab(_ index: Int, at point: CGPoint) {
        hold = CompanionHold(index: index, target: point)
    }

    public mutating func drag(to point: CGPoint) {
        hold?.target = point
    }

    public func distance(to point: CGPoint) -> Double {
        creaturePositions.map { hypot($0.x - point.x, $0.y - point.y) }.min() ?? .greatestFiniteMagnitude
    }
}

extension CGPoint {
    mutating func shift(by offset: CGPoint) {
        x += offset.x
        y += offset.y
    }
}
