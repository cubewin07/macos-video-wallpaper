import CoreGraphics
import Foundation

/// Which toys lie about on the desktop, and how they behave.
public struct DeskToys: Codable, Equatable, Sendable {
    public var isOn: Bool
    public var kinds: [DeskToy.Kind]
    /// Share of ordinary gravity, `0.1...1.5`: low is like the moon.
    public var gravity: Double
    /// Size against the usual, `0.6...1.8`.
    public var scale: Double

    public init(isOn: Bool = false, kinds: [DeskToy.Kind] = DeskToy.Kind.allCases, gravity: Double = 1, scale: Double = 1) {
        self.isOn = isOn
        self.kinds = kinds
        self.gravity = gravity
        self.scale = scale
    }

    public static let standard = DeskToys()

    /// Keys added in later versions may be missing, and later toys unknown.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        kinds = try values.decodeIfPresent([String].self, forKey: .kinds)?.compactMap(DeskToy.Kind.init)
            ?? DeskToy.Kind.allCases
        gravity = min(1.5, max(0.1, try values.decodeIfPresent(Double.self, forKey: .gravity) ?? 1))
        scale = min(1.8, max(0.6, try values.decodeIfPresent(Double.self, forKey: .scale) ?? 1))
    }

    /// Takes a toy out or puts it away. The last one put away switches the toys off, and the first
    /// one taken out after that switches them on again.
    public mutating func set(_ kind: DeskToy.Kind, out: Bool) {
        let wasEmpty = kinds.isEmpty
        kinds.removeAll { $0 == kind }
        if out { kinds.append(kind) }
        kinds.sort { $0.order < $1.order }
        if kinds.isEmpty { isOn = false } else if wasEmpty { isOn = true }
    }
}

/// One round body on the desk. It spins, rolls, bounces and is thrown.
public struct DeskToy: Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Light and lively: the air slows it and its spin bends its flight.
        case beachBall
        /// Heavy and dull: it rolls to a stop, trailing its loose end.
        case yarn
        /// Floats on its string, and pops when clicked.
        case balloon

        public var title: String {
            switch self {
            case .beachBall: "Beach Ball"
            case .yarn: "Yarn"
            case .balloon: "Balloon"
            }
        }

        var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
        /// At scale 1, in points.
        public var radius: Double {
            switch self {
            case .beachBall: 30
            case .yarn: 20
            case .balloon: 27
            }
        }
        /// Against the beach ball.
        var mass: Double {
            switch self {
            case .beachBall: 1
            case .yarn: 1.8
            case .balloon: 0.3
            }
        }
        /// Share of the speed into a surface that comes back out.
        var restitution: Double {
            switch self {
            case .beachBall: 0.74
            case .yarn: 0.34
            case .balloon: 0.5
            }
        }
        var friction: Double {
            switch self {
            case .beachBall: 0.55
            case .yarn: 0.85
            case .balloon: 0.2
            }
        }
        /// Speed at which drag balances ordinary gravity, points per second.
        var terminalSpeed: Double {
            switch self {
            case .beachBall: 1250
            case .yarn: 3000
            case .balloon: 420
            }
        }
        /// How quickly rolling dies out, per second.
        var rollingLoss: Double {
            switch self {
            case .beachBall: 0.45
            case .yarn: 1.3
            case .balloon: 2
            }
        }
    }

    public var kind: Kind
    public var position: CGPoint
    public var velocity: CGPoint = .zero
    /// Turned clockwise on screen, radians.
    public var angle = 0.0
    public var spin = 0.0
    public var radius: Double
    /// Flattened (`+`) or stretched against the last thing it struck, about `squashAxis`.
    public private(set) var squash = 0.0
    public private(set) var squashAxis = Double.pi / 2
    private var squashSpeed = 0.0
    /// The balloon's string or the yarn's loose end; empty for a ball.
    public internal(set) var cord: ToyCord?
    /// `0...1` while a popped balloon is blown up again.
    public internal(set) var inflation = 1.0
    /// Seconds until a popped balloon comes back.
    public internal(set) var popped = 0.0
    /// Windows that came down over it, which it is now behind.
    var behind: Set<UInt32> = []
    /// Seconds it has been out of sight behind windows.
    var hidden = 0.0
    var isTouching = false
    /// Thrown or tapped by the user and not yet come to rest.
    var isTossed = false

    init(kind: Kind, position: CGPoint, scale: Double) {
        self.kind = kind
        self.position = position
        radius = kind.radius * scale
        switch kind {
        case .beachBall: break
        case .yarn: cord = ToyCord(from: position, count: 15, segment: 7 * scale)
        case .balloon: cord = ToyCord(from: position, count: 10, segment: 8 * scale)
        }
    }

    public var isOut: Bool { popped <= 0 }
    public var speed: Double { hypot(velocity.x, velocity.y) }

    /// Fastest spin, radians per second.
    static let maxSpin = 45.0

    /// Comes up against a surface at `depth` with `normal` pointing out of it, itself moving at
    /// `surface`. Friction trades sliding for spin, so a ball that lands spinning kicks off
    /// sideways and one that slides starts to roll. Returns the speed it struck with.
    @discardableResult
    mutating func strike(normal n: CGVector, depth: Double, surface: CGPoint = .zero, dt: Double) -> Double {
        position.x += n.dx * depth
        position.y += n.dy * depth
        let along = CGVector(dx: -n.dy, dy: n.dx)
        let slide = CGPoint(x: velocity.x - surface.x, y: velocity.y - surface.y)
        let into = slide.x * n.dx + slide.y * n.dy
        guard into < 0 else { return 0 }
        isTouching = true
        // What only gravity pressed on is resting, and stays down
        let push = -into * (1 + (into < -75 ? kind.restitution : 0))
        velocity.x += n.dx * push
        velocity.y += n.dy * push
        // A thin shell takes 2/5 of the slip to start rolling
        let slip = slide.x * along.dx + slide.y * along.dy - spin * radius
        let grip = min(kind.friction * push, max(-kind.friction * push, -slip * 0.4))
        velocity.x += along.dx * grip
        velocity.y += along.dy * grip
        spin -= 1.5 * grip / max(1, radius)
        if into > -75 {
            // Rolling: it loses speed against the surface it is on, not against the screen
            let rolling = (velocity.x - surface.x) * along.dx + (velocity.y - surface.y) * along.dy
            let lost = rolling * (1 - exp(-kind.rollingLoss * dt)) + (abs(rolling) < 5 ? rolling * 0.1 : 0)
            velocity.x -= along.dx * lost
            velocity.y -= along.dy * lost
            spin -= lost / max(1, radius)
        } else {
            jolt(-into, normal: n)
        }
        return -into
    }

    mutating func jolt(_ speed: Double, normal: CGVector) {
        squashAxis = atan2(normal.dy, normal.dx)
        squashSpeed += min(9, speed / 110)
    }

    /// The shell rings like a stiff spring after a knock.
    mutating func settleShape(dt: Double) {
        let omega = kind == .yarn ? 34.0 : 26.0
        let damping = kind == .yarn ? 0.6 : 0.22
        squashSpeed += (-omega * omega * squash - 2 * damping * omega * squashSpeed) * dt
        squash = min(0.32, max(-0.2, squash + squashSpeed * dt))
        spin = min(Self.maxSpin, max(-Self.maxSpin, spin))
        angle += spin * dt
        if abs(angle) > 64 * .pi { angle = angle.remainder(dividingBy: 2 * .pi) }
    }
}

/// A limp cord hanging from one end: points kept a segment apart, each remembering where it was.
public struct ToyCord: Equatable, Sendable {
    public private(set) var points: [CGPoint]
    private var previous: [CGPoint]
    public let segment: Double

    init(from anchor: CGPoint, count: Int, segment: Double) {
        points = (0..<count).map { CGPoint(x: anchor.x, y: anchor.y + Double($0) * segment) }
        previous = points
        self.segment = segment
    }

    mutating func shift(by offset: CGPoint) {
        for i in points.indices {
            points[i].shift(by: offset)
            previous[i].shift(by: offset)
        }
    }

    /// `ground` gives the height of the surface under a point, if there is one.
    mutating func advance(from anchor: CGPoint, gravity: Double, drag: Double, air: CGPoint, dt: Double,
                          ground: (CGPoint) -> CGFloat?) {
        // Carried off at once, it goes along instead of whipping after
        if hypot(anchor.x - points[0].x, anchor.y - points[0].y) > segment * Double(points.count) {
            shift(by: CGPoint(x: anchor.x - points[0].x, y: anchor.y - points[0].y))
        }
        let keep = exp(-drag * dt)
        for i in points.indices.dropFirst() {
            var vx = (points[i].x - previous[i].x) / dt, vy = (points[i].y - previous[i].y) / dt
            vx = air.x + (vx - air.x) * keep
            vy = air.y + (vy - air.y) * keep + gravity * dt
            previous[i] = points[i]
            points[i].x += vx * dt
            points[i].y += vy * dt
        }
        points[0] = anchor
        previous[0] = anchor
        for _ in 0..<6 {
            for i in 1..<points.count {
                let dx = points[i].x - points[i - 1].x, dy = points[i].y - points[i - 1].y
                let length = max(0.001, hypot(dx, dy))
                // Slack is fine, stretch is not
                guard length > segment else { continue }
                let share = (length - segment) / length * (i == 1 ? 1 : 0.5)
                points[i].x -= dx * share
                points[i].y -= dy * share
                if i > 1 {
                    points[i - 1].x += dx * share
                    points[i - 1].y += dy * share
                }
            }
        }
        for i in points.indices.dropFirst() {
            guard let y = ground(points[i]), points[i].y > y - 1 else { continue }
            points[i].y = y - 1
            // Lying on something, it drags
            previous[i].x += (points[i].x - previous[i].x) * min(1, dt * 30)
            previous[i].y = points[i].y
        }
    }
}
