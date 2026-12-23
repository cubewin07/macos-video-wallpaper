import CoreGraphics
import Foundation

/// A surface a companion can stand on: the visible part of a window's top edge, or a screen's floor.
public struct CompanionLedge: Equatable, Sendable {
    /// The window's number, or `0` for a floor.
    public var id: UInt32
    public var minX: CGFloat
    public var maxX: CGFloat
    public var y: CGFloat
    /// The window's (or screen's) top left corner, so a rider moves along with it.
    public var anchor: CGPoint

    public init(id: UInt32, minX: CGFloat, maxX: CGFloat, y: CGFloat, anchor: CGPoint? = nil) {
        self.id = id
        self.minX = minX
        self.maxX = maxX
        self.y = y
        self.anchor = anchor ?? CGPoint(x: minX, y: y)
    }

    public func spans(_ x: CGFloat) -> Bool { x >= minX && x <= maxX }
}

extension CompanionWorld {
    /// The first surface at or below `point` in its column.
    public func ledge(under point: CGPoint, tolerance: CGFloat = 2) -> CompanionLedge? {
        ledges.filter { $0.spans(point.x) && $0.y >= point.y - tolerance }.min { $0.y < $1.y }
    }

    /// Where a flying body of `radius` going from `start` to `end` first strikes a window, and the
    /// side it strikes. Nil on a clear path, or when it starts inside the window.
    public func collision(from start: CGPoint, to end: CGPoint, radius: CGFloat)
        -> (point: CGPoint, normal: CGVector)? {
        guard isSolid else { return nil }
        let dx = end.x - start.x, dy = end.y - start.y
        var first: (time: CGFloat, normal: CGVector)?
        for window in obstacles {
            // A body let go right beside a window is only stopped by the window itself
            let grown = window.insetBy(dx: -radius, dy: -radius)
            let rect = grown.contains(start) ? window : grown
            guard !rect.contains(start) else { continue }
            var enter: CGFloat = 0, leave: CGFloat = 1
            var normal = CGVector.zero
            for (from, delta, low, high, axis) in [
                (start.x, dx, rect.minX, rect.maxX, CGVector(dx: 1, dy: 0)),
                (start.y, dy, rect.minY, rect.maxY, CGVector(dx: 0, dy: 1)),
            ] {
                if abs(delta) < 1e-9 {
                    if from <= low || from >= high { leave = -1 }
                    continue
                }
                let near = ((delta > 0 ? low : high) - from) / delta
                let far = ((delta > 0 ? high : low) - from) / delta
                if near >= enter {
                    enter = near
                    let sign: CGFloat = delta > 0 ? -1 : 1
                    normal = CGVector(dx: axis.dx * sign, dy: axis.dy * sign)
                }
                leave = min(leave, far)
            }
            guard normal != .zero, enter <= leave, enter < first?.time ?? 2 else { continue }
            first = (enter, normal)
        }
        guard let first else { return nil }
        return (CGPoint(x: start.x + dx * first.time + first.normal.dx * 0.5,
                        y: start.y + dy * first.time + first.normal.dy * 0.5), first.normal)
    }

    /// Bounces a thrown body off the window it flew into since `start`. True when it hit one.
    func bounce(_ position: inout CGPoint, _ velocity: inout CGPoint, from start: CGPoint, radius: CGFloat,
                restitution: Double = 0.55) -> Bool {
        guard let hit = collision(from: start, to: position, radius: radius) else { return false }
        position = hit.point
        let into = velocity.x * hit.normal.dx + velocity.y * hit.normal.dy
        if into < 0 {
            velocity.x -= (1 + restitution) * into * hit.normal.dx
            velocity.y -= (1 + restitution) * into * hit.normal.dy
        }
        return true
    }

    /// The way out of the windows covering `point` (or within `margin` of it), and how urgent it
    /// is in `0...1`. Only exits that stay on a screen count.
    public func obstaclePush(at point: CGPoint, margin: CGFloat) -> (direction: CGVector, strength: Double)? {
        var sum = CGVector.zero
        var strength = 0.0
        for rect in obstacles {
            let grown = rect.insetBy(dx: -margin, dy: -margin)
            guard grown.contains(point) else { continue }
            let exits: [(depth: CGFloat, direction: CGVector, out: CGPoint)] = [
                (point.x - grown.minX, CGVector(dx: -1, dy: 0), CGPoint(x: grown.minX, y: point.y)),
                (grown.maxX - point.x, CGVector(dx: 1, dy: 0), CGPoint(x: grown.maxX, y: point.y)),
                (point.y - grown.minY, CGVector(dx: 0, dy: -1), CGPoint(x: point.x, y: grown.minY)),
                (grown.maxY - point.y, CGVector(dx: 0, dy: 1), CGPoint(x: point.x, y: grown.maxY)),
            ]
            let open = exits.filter { exit in
                screens.contains { $0.isActive && $0.frame.insetBy(dx: 30, dy: 30).contains(exit.out) }
            }
            guard let best = open.min(by: { $0.depth < $1.depth }) else { continue }
            let urgency = min(1, Double(best.depth / max(1, margin * 2)))
            sum.dx += best.direction.dx * urgency
            sum.dy += best.direction.dy * urgency
            strength = max(strength, urgency)
        }
        let length = hypot(sum.dx, sum.dy)
        guard length > 0.001 else { return nil }
        return (CGVector(dx: sum.dx / length, dy: sum.dy / length), strength)
    }
}

extension CompanionWorld {
    /// Makes the windows solid, in place of the ones before.
    public mutating func furnish(with windows: WindowSnapshot) {
        isSolid = true
        (ledges, obstacles, windowIDs) = windows.surfaces(on: screens)
    }
}

extension WindowSnapshot {
    /// The ledges and obstacles these windows make on the companions' desk, and the window each
    /// obstacle is.
    fileprivate func surfaces(on screens: [CompanionWorld.Screen])
        -> (ledges: [CompanionLedge], obstacles: [CGRect], ids: [UInt32]) {
        let solid = windows.filter {
            $0.isNormal && $0.isOpaque && $0.bounds.width >= 120 && $0.bounds.height >= 80
        }
        var ledges: [CompanionLedge] = []
        var obstacles: [CGRect] = []
        var ids: [UInt32] = []
        for screen in screens where screen.isActive {
            let frame = screen.frame
            ledges.append(CompanionLedge(id: 0, minX: frame.minX, maxX: frame.maxX, y: screen.floorY,
                                         anchor: frame.origin))
            for (index, window) in solid.enumerated() {
                let clipped = window.bounds.intersection(frame)
                guard !clipped.isNull, !clipped.isEmpty else { continue }
                obstacles.append(clipped)
                ids.append(window.id)
                let y = window.bounds.minY
                // Too close to the menu bar or the floor to stand on
                guard y >= frame.minY + 60, y <= screen.floorY - 40 else { continue }
                var spans = [(clipped.minX, clipped.maxX)]
                for front in solid[..<index]
                where front.bounds.minY < y && front.bounds.maxY > y - 40 {
                    spans = spans.flatMap { span -> [(CGFloat, CGFloat)] in
                        var left: [(CGFloat, CGFloat)] = []
                        if front.bounds.minX > span.0 { left.append((span.0, min(span.1, front.bounds.minX))) }
                        if front.bounds.maxX < span.1 { left.append((max(span.0, front.bounds.maxX), span.1)) }
                        return left
                    }
                }
                ledges += spans.filter { $0.1 - $0.0 >= 80 }.map {
                    CompanionLedge(id: window.id, minX: $0.0, maxX: $0.1, y: y, anchor: window.bounds.origin)
                }
            }
        }
        return (ledges, obstacles, ids)
    }
}
