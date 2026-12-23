import CoreGraphics
import Foundation

/// The desk the companions live on, in global display coordinates: origin at the top left of the
/// main display, y growing downward. With one screen at the origin it is the old per-monitor pond.
public struct CompanionWorld: Equatable, Sendable {
    public struct Screen: Equatable, Sendable {
        public var frame: CGRect
        /// Bottom of the usable area: the top of the Dock, or the bottom edge of the screen.
        public var floorY: CGFloat
        /// False while the monitor is paused or hidden: creatures there freeze and none enter.
        public var isActive: Bool

        public init(frame: CGRect, floorY: CGFloat? = nil, isActive: Bool = true) {
            self.frame = frame
            self.floorY = floorY ?? frame.maxY
            self.isActive = isActive
        }
    }

    public enum Edge: CaseIterable, Sendable {
        case left, right, top, bottom
    }

    public struct Neighbor: Equatable, Sendable {
        public var frame: CGRect
        /// Middle of the stretch of edge the two screens share.
        public var portal: CGPoint
    }

    /// Space kept between a creature and the closed edges of a screen.
    public struct Padding: Sendable {
        public var x: CGFloat
        public var top: CGFloat
        public var bottom: CGFloat

        public init(x: CGFloat, top: CGFloat, bottom: CGFloat) {
            self.x = x
            self.top = top
            self.bottom = bottom
        }

        public init(_ all: CGFloat) { self.init(x: all, top: all, bottom: all) }
    }

    public var screens: [Screen]
    /// Windows are solid: the fox stands on ledges and the others keep out of windows.
    public var isSolid = false
    public var ledges: [CompanionLedge] = []
    public var obstacles: [CGRect] = []
    /// The window behind each of `obstacles`, in the same order.
    public var windowIDs: [UInt32] = []
    /// Set while the pointer is over bare desktop and companions notice it.
    public var pointer: CompanionPointer?
    /// Wind over the whole desk.
    public var wind = DeskWind()
    /// Toys the creatures can see and play with.
    var toys: [ToySight] = []

    public init(screens: [Screen]) {
        self.screens = screens
    }

    public init(bounds: CGSize) {
        self.init(screens: [Screen(frame: CGRect(origin: .zero, size: bounds))])
    }

    private var active: [Screen] { screens.filter(\.isActive) }

    /// The active screen holding `point`, else the nearest one.
    public func region(of point: CGPoint) -> CGRect {
        let active = active
        if let holding = active.first(where: { $0.frame.contains(point) }) { return holding.frame }
        return active.min { Self.distance(point, to: $0.frame) < Self.distance(point, to: $1.frame) }?.frame
            ?? screens.first?.frame ?? .zero
    }

    /// True on a paused screen, where nothing moves.
    public func isFrozen(_ point: CGPoint) -> Bool {
        screens.contains { !$0.isActive && $0.frame.contains(point) }
            && !active.contains { $0.frame.contains(point) }
    }

    /// True when another active screen continues past this edge at the point's height or column.
    public func isOpen(_ edge: Edge, of region: CGRect, at point: CGPoint) -> Bool {
        active.contains { screen in
            let other = screen.frame
            guard other != region else { return false }
            let slack: CGFloat = 2
            switch edge {
            case .left: return abs(other.maxX - region.minX) <= slack && point.y >= other.minY && point.y <= other.maxY
            case .right: return abs(other.minX - region.maxX) <= slack && point.y >= other.minY && point.y <= other.maxY
            case .top: return abs(other.maxY - region.minY) <= slack && point.x >= other.minX && point.x <= other.maxX
            case .bottom: return abs(other.minY - region.maxY) <= slack && point.x >= other.minX && point.x <= other.maxX
            }
        }
    }

    public func neighbors(of region: CGRect) -> [Neighbor] {
        let slack: CGFloat = 2
        return active.compactMap { screen in
            let other = screen.frame
            guard other != region else { return nil }
            let top = max(other.minY, region.minY), bottom = min(other.maxY, region.maxY)
            let left = max(other.minX, region.minX), right = min(other.maxX, region.maxX)
            if bottom > top, abs(other.maxX - region.minX) <= slack {
                return Neighbor(frame: other, portal: CGPoint(x: region.minX, y: (top + bottom) / 2))
            }
            if bottom > top, abs(other.minX - region.maxX) <= slack {
                return Neighbor(frame: other, portal: CGPoint(x: region.maxX, y: (top + bottom) / 2))
            }
            if right > left, abs(other.maxY - region.minY) <= slack {
                return Neighbor(frame: other, portal: CGPoint(x: (left + right) / 2, y: region.minY))
            }
            if right > left, abs(other.minY - region.maxY) <= slack {
                return Neighbor(frame: other, portal: CGPoint(x: (left + right) / 2, y: region.maxY))
            }
            return nil
        }
    }

    /// The nearest point inside the active screens. Edges shared with another screen let a
    /// creature through; all others hold it `padding` away.
    public func confine(_ point: CGPoint, padding: (CGRect) -> Padding) -> CGPoint {
        var best: CGPoint?
        var bestDistance = Double.greatestFiniteMagnitude
        for screen in active {
            let frame = screen.frame
            var result = CGPoint(x: min(max(point.x, frame.minX), frame.maxX),
                                 y: min(max(point.y, frame.minY), frame.maxY))
            let pad = padding(frame)
            if !isOpen(.left, of: frame, at: result) { result.x = max(result.x, frame.minX + pad.x) }
            if !isOpen(.right, of: frame, at: result) { result.x = min(result.x, frame.maxX - pad.x) }
            if !isOpen(.top, of: frame, at: result) { result.y = max(result.y, frame.minY + pad.top) }
            if !isOpen(.bottom, of: frame, at: result) { result.y = min(result.y, frame.maxY - pad.bottom) }
            let distance = hypot(result.x - point.x, result.y - point.y)
            if distance < bestDistance {
                best = result
                bestDistance = distance
            }
        }
        return best ?? point
    }

    /// How hard the edges of `region` push back at `point`, `0...1` per axis, within the margins.
    /// A travelling creature is not pushed back from an edge it may cross.
    public func edgePressure(at point: CGPoint, in region: CGRect, marginX: Double, marginY: Double,
                             crossing: Bool) -> (x: Double, y: Double) {
        func open(_ edge: Edge) -> Bool { crossing && isOpen(edge, of: region, at: point) }
        let left = open(.left) ? 0 : max(0, (marginX - (point.x - region.minX)) / marginX)
        let right = open(.right) ? 0 : max(0, (marginX - (region.maxX - point.x)) / marginX)
        let top = open(.top) ? 0 : max(0, (marginY - (point.y - region.minY)) / marginY)
        let bottom = open(.bottom) ? 0 : max(0, (marginY - (region.maxY - point.y)) / marginY)
        return (max(left, right), max(top, bottom))
    }

    private static func distance(_ point: CGPoint, to rect: CGRect) -> Double {
        hypot(max(rect.minX - point.x, 0, point.x - rect.maxX), max(rect.minY - point.y, 0, point.y - rect.maxY))
    }
}

/// Now and then sends one creature to a neighbouring screen. Deterministic: the waits and the
/// destinations follow from the creature's number and how many trips it has made.
public struct CompanionRoaming: Equatable, Sendable {
    public private(set) var destination: CGRect?
    private var portal = CGPoint.zero
    private var countdown: Double
    private var age = 0.0
    private var trips = 0
    private let number: Int

    public init(number: Int = 0) {
        self.number = number
        countdown = 9 + Double((number * 7) % 17)
    }

    public var isTravelling: Bool { destination != nil }

    /// The point to head for while travelling, or nil when staying put.
    public mutating func update(dt: Double, position: CGPoint, world: CompanionWorld) -> CGPoint? {
        if let destination {
            age += dt
            let arrived = destination.insetBy(dx: destination.width * 0.2, dy: destination.height * 0.2)
                .contains(position)
            let stillThere = world.screens.contains { $0.isActive && $0.frame == destination }
            if arrived || age > 45 || !stillThere {
                finish()
                return nil
            }
            if destination.contains(position) { return CGPoint(x: destination.midX, y: destination.midY) }
            // Aim a little beyond the shared edge so the creature carries through it
            let dx = destination.midX - portal.x, dy = destination.midY - portal.y
            let length = max(1, hypot(dx, dy))
            let near = hypot(portal.x - position.x, portal.y - position.y) < 160
            return near ? CGPoint(x: portal.x + dx / length * 140, y: portal.y + dy / length * 140) : portal
        }
        countdown -= dt
        guard countdown <= 0 else { return nil }
        let neighbors = world.neighbors(of: world.region(of: position))
        guard !neighbors.isEmpty else {
            countdown = 10
            return nil
        }
        let next = neighbors[(trips + number) % neighbors.count]
        destination = next.frame
        portal = next.portal
        age = 0
        return next.portal
    }

    private mutating func finish() {
        destination = nil
        trips += 1
        countdown = 22 + Double((trips * 11 + number * 5) % 29)
    }
}

/// Turns display-link frame times into equal simulation steps, so motion does not depend on the
/// frame rate.
public struct FixedStepClock: Equatable, Sendable {
    public static let step = 1.0 / 120.0
    private var owed = 0.0

    public init() {}

    /// How many steps of `step` seconds cover this frame.
    public mutating func steps(for dt: Double) -> Int {
        owed += min(max(dt, 0), 0.05)
        var count = Int((owed / Self.step).rounded(.down))
        // Frame times jitter a little around whole steps; snapping keeps motion even
        if owed - Double(count) * Self.step > Self.step * 0.75 { count += 1 }
        owed = max(-Self.step * 0.25, owed - Double(count) * Self.step)
        return count
    }

    public mutating func reset() { owed = 0 }
}
