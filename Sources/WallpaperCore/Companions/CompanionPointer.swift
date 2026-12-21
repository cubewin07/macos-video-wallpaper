import CoreGraphics
import Foundation

/// The pointer over bare desktop, as companions notice it.
public struct CompanionPointer: Equatable, Sendable {
    public var position: CGPoint
    public var velocity: CGPoint
    /// Seconds it has stayed about still.
    public var still: Double

    public init(position: CGPoint, velocity: CGPoint = .zero, still: Double = 0) {
        self.position = position
        self.velocity = velocity
        self.still = still
    }

    public var speed: Double { hypot(velocity.x, velocity.y) }

    public func distance(to point: CGPoint) -> Double { hypot(position.x - point.x, position.y - point.y) }
}

/// Turns pointer positions, one per frame, into a smoothed pointer.
public struct PointerTracker: Equatable, Sendable {
    private var last: CompanionPointer?

    public init() {}

    public mutating func update(to position: CGPoint, dt: Double) -> CompanionPointer {
        guard var pointer = last, dt > 0 else {
            let pointer = CompanionPointer(position: position)
            last = pointer
            return pointer
        }
        let blend = 1 - exp(-dt * 20)
        pointer.velocity.x += ((position.x - pointer.position.x) / dt - pointer.velocity.x) * blend
        pointer.velocity.y += ((position.y - pointer.position.y) / dt - pointer.velocity.y) * blend
        pointer.position = position
        pointer.still = pointer.speed < 30 ? pointer.still + dt : 0
        last = pointer
        return pointer
    }

    public mutating func reset() { last = nil }
}

/// A creature held by the pointer: which one, and where the hand is.
public struct CompanionHold: Equatable, Sendable {
    public var index: Int
    public var target: CGPoint

    public init(index: Int, target: CGPoint) {
        self.index = index
        self.target = target
    }

    /// The fastest a creature can be thrown, points per second.
    public static let maxThrow = 1600.0

    /// Draws a held body after the hand on a critically damped spring, so it lags and swings.
    func follow(_ position: inout CGPoint, _ velocity: inout CGPoint, dt: Double) {
        let omega = 16.0
        velocity.x += (omega * omega * (target.x - position.x) - 2 * omega * velocity.x) * dt
        velocity.y += (omega * omega * (target.y - position.y) - 2 * omega * velocity.y) * dt
        position.x += velocity.x * dt
        position.y += velocity.y * dt
    }

    static func clamped(_ velocity: CGPoint) -> CGPoint {
        let speed = hypot(velocity.x, velocity.y)
        guard speed > maxThrow else { return velocity }
        return CGPoint(x: velocity.x / speed * maxThrow, y: velocity.y / speed * maxThrow)
    }
}
