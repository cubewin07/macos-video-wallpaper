import CoreGraphics
import Foundation

/// What falls over the desktop, how much of it, and the wind that carries it.
public struct DeskWeather: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Piles up on windows and slides off when they move.
        case snow
        /// Splashes on whatever it hits.
        case rain
        /// Flutter down, lie about and are blown up again.
        case leaves

        public var title: String { rawValue.capitalized }

        /// Desktop area per falling piece at full amount, in square points.
        var room: Double {
            switch self {
            case .snow: 5200
            case .rain: 7500
            case .leaves: 42000
            }
        }
    }

    public var isOn: Bool
    public var kind: Kind
    /// `0.1...1`.
    public var amount: Double
    /// `-1...1`: a gale from the right, still air, a gale from the left.
    public var wind: Double

    public init(isOn: Bool = false, kind: Kind = .snow, amount: Double = 0.5, wind: Double = 0.2) {
        self.isOn = isOn
        self.kind = kind
        self.amount = amount
        self.wind = wind
    }

    public static let standard = DeskWeather()

    /// Keys added in later versions may be missing, and later kinds unknown.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let known = try values.decodeIfPresent(String.self, forKey: .kind).map(Kind.init)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        kind = (known ?? .snow) ?? .snow
        amount = min(1, max(0.1, try values.decodeIfPresent(Double.self, forKey: .amount) ?? 0.5))
        wind = min(1, max(-1, try values.decodeIfPresent(Double.self, forKey: .wind) ?? 0.2))
    }
}

/// Wind over the whole desk: a steady draught with gusts whose fronts travel along with it, so
/// what stands upwind feels them first. Everything light on the desk moves in the same air.
public struct DeskWind: Equatable, Sendable {
    public var strength: Double
    public var time: Double

    public init(strength: Double = 0, time: Double = 0) {
        self.strength = strength
        self.time = time
    }

    public static let gale = 340.0

    public func velocity(at point: CGPoint) -> CGPoint {
        guard strength != 0 else { return .zero }
        let along = strength > 0 ? point.x : -point.x
        let front = time - along / 620
        let gust = pow(0.5 + 0.5 * sin(front * 0.62) * sin(front * 0.23 + 1.3), 3)
        let speed = strength * Self.gale * (0.4 + 1.1 * gust)
        let eddy = sin(point.y * 0.011 + time * 1.7) * cos(point.x * 0.008 - time * 1.1)
        return CGPoint(x: speed * (1 + 0.25 * eddy), y: abs(speed) * 0.16 * sin(point.x * 0.009 - time * 1.4))
    }
}

/// Something that moves through the weather: it wades through snow and kicks up leaves.
public struct WeatherMover: Equatable, Sendable {
    public var position: CGPoint
    public var velocity: CGPoint
    public var radius: Double

    public init(position: CGPoint, velocity: CGPoint, radius: Double) {
        self.position = position
        self.velocity = velocity
        self.radius = radius
    }
}

/// The weather over one desk.
public struct WeatherSky: Equatable, Sendable {
    /// One piece in the air.
    public struct Drop: Equatable, Sendable {
        public internal(set) var kind: DeskWeather.Kind
        public internal(set) var position: CGPoint
        public internal(set) var velocity = CGPoint.zero
        public internal(set) var size: Double
        /// `0` far to `1` near.
        public internal(set) var depth: Double
        /// A leaf's tilt on screen and how it turns, in radians.
        public internal(set) var angle: Double
        public internal(set) var spin = 0.0
        /// Which of a kind's looks it has.
        public internal(set) var look: Int
        var phase: Double
        var home: Int
        /// Knocked off a ledge: it does not come round again from the top.
        var isLoose = false
        /// The window it was shaken off, which it falls past.
        var shaken: UInt32?
        /// On a pond, the height at which rain meets the water.
        var surface: Double?
    }

    /// A leaf lying on a ledge.
    public struct Leaf: Equatable, Sendable {
        public fileprivate(set) var position: CGPoint
        public fileprivate(set) var angle: Double
        public fileprivate(set) var size: Double
        public fileprivate(set) var look: Int
        public fileprivate(set) var age = 0.0
        var ledge: UInt32
        var stay: Double
        /// Fades over its last seconds.
        public var opacity: Double { min(1, max(0, (stay - age) / 3)) }
    }

    /// A drop of a splash.
    public struct Splash: Equatable, Sendable {
        public fileprivate(set) var position: CGPoint
        var velocity: CGPoint
        var age = 0.0
        static let duration = 0.34
        public var opacity: Double { max(0, 1 - age / Self.duration) }
    }

    /// Snow lying on one ledge: a height for every few points along it.
    public struct Drift: Equatable, Sendable {
        public static let cell = 6.0
        public fileprivate(set) var ledge: CompanionLedge
        public fileprivate(set) var heights: [Double]

        init(on ledge: CompanionLedge) {
            self.ledge = ledge
            heights = Array(repeating: 0, count: max(1, Int((ledge.maxX - ledge.minX) / Self.cell)))
        }

        public var isFloor: Bool { ledge.id == 0 }
        /// Deep enough to look right without burying the desktop.
        var limit: Double { isFloor ? 34 : 22 }
        public var deepest: Double { heights.max() ?? 0 }
        func x(_ cell: Int) -> CGFloat { ledge.minX + (Double(cell) + 0.5) * Self.cell }

        func cells(from low: CGFloat, to high: CGFloat) -> Range<Int> {
            let first = min(heights.count, max(0, Int((low - ledge.minX) / Self.cell)))
            return first..<max(first, min(heights.count, Int((high - ledge.minX) / Self.cell) + 1))
        }

        public func height(at x: CGFloat) -> Double {
            let index = Int((x - ledge.minX) / Self.cell)
            return heights.indices.contains(index) ? heights[index] : 0
        }

        mutating func add(_ volume: Double, at x: CGFloat) {
            let index = min(heights.count - 1, max(0, Int((x - ledge.minX) / Self.cell)))
            let room = max(0, 1 - heights[index] / limit)
            heights[index] += volume / Self.cell * room
        }

        /// Slopes steeper than snow can hold slump, and the wind creeps it along. Ends round off
        /// because there is nothing beyond them to lean on.
        mutating func settle(dt: Double, wind: Double, melts: Bool) {
            let steepest = Self.cell * 0.45
            let share = min(0.45, dt * 14)
            for i in 0..<heights.count - 1 {
                let step = heights[i] - heights[i + 1]
                if abs(step) > steepest {
                    let slump = (abs(step) - steepest) * 0.5 * share * (step > 0 ? 1 : -1)
                    heights[i] -= slump
                    heights[i + 1] += slump
                }
            }
            for end in [0, heights.count - 1] where !isFloor {
                heights[end] -= max(0, heights[end] - steepest) * share
            }
            let creep = min(0.2, abs(wind) / DeskWind.gale * 0.6 * dt)
            if creep > 0.0001 {
                let order = wind > 0 ? Array(stride(from: heights.count - 2, through: 0, by: -1)) : Array(1..<max(1, heights.count))
                for i in order where heights[i] > 2 {
                    let moved = (heights[i] - 2) * creep
                    heights[i] -= moved
                    heights[i + (wind > 0 ? 1 : -1)] += moved
                }
            }
            if melts { for i in heights.indices { heights[i] = max(0, heights[i] - 0.7 * dt) } }
        }

        /// Pressed down under a round body standing on the ledge; some of it is pushed aside.
        mutating func press(under body: WeatherMover) {
            guard body.position.x > ledge.minX - body.radius, body.position.x < ledge.maxX + body.radius,
                  body.position.y < ledge.y, body.position.y + body.radius > ledge.y - limit else { return }
            var moved = 0.0
            let under = cells(from: body.position.x - body.radius, to: body.position.x + body.radius)
            for i in under {
                let across = x(i) - body.position.x
                let drop = (max(0, body.radius * body.radius - across * across)).squareRoot()
                // What stays under it is packed to a thin crust
                let room = max(1.2, ledge.y - body.position.y - drop)
                guard heights[i] > room else { continue }
                moved += heights[i] - room
                heights[i] = room
            }
            guard moved > 0.01 else { return }
            for side in [under.lowerBound - 1, under.upperBound] where heights.indices.contains(side) {
                heights[side] = min(limit * 1.2, heights[side] + moved * 0.3)
            }
        }
    }

    public private(set) var drops: [Drop] = []
    public private(set) var leaves: [Leaf] = []
    public private(set) var splashes: [Splash] = []
    public private(set) var ripples: [CompanionRipple] = []
    public private(set) var drifts: [Drift] = []
    public private(set) var wind = DeskWind()
    public private(set) var settings = DeskWeather.standard
    private var rng = CompanionRNG(seed: 0x5EED, monitorIndex: 0)
    private var ledges: [CompanionLedge] = []
    private var frames: [CGRect] = []

    public init() {}

    /// Nothing falling and nothing left of it.
    public var isClear: Bool {
        !settings.isOn && drops.isEmpty && drifts.isEmpty && leaves.isEmpty && splashes.isEmpty && ripples.isEmpty
    }

    /// Changes the weather. What is in the air still comes down, and snow melts.
    public mutating func set(_ weather: DeskWeather) {
        settings = weather
        wind.strength = weather.isOn ? weather.wind : 0
    }

    static let maxDrops = 1100

    /// `isPond`: the desk is water seen from above, so rain rings all over it.
    public mutating func step(dt rawDt: Double, world: CompanionWorld, movers: [WeatherMover] = [], isPond: Bool = false) {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0, !isClear else { return }
        wind.time += dt
        var world = world
        world.wind = wind
        if world.screens.map(\.frame) != frames {
            frames = world.screens.map(\.frame)
            // A monitor that went takes its weather along
            drops.removeAll { $0.home >= frames.count }
        }
        // A paused monitor has no ledges for now; what lies there waits as it was
        let waiting = world.screens.allSatisfy(\.isActive) ? [] : ledges.filter {
            world.isFrozen(CGPoint(x: ($0.minX + $0.maxX) / 2, y: $0.y - 1))
        }
        follow(world.ledges + waiting)
        stock(world.screens, isPond: isPond)

        var landed: [Int] = []
        for i in drops.indices where drops[i].home < world.screens.count && world.screens[drops[i].home].isActive {
            if advance(i, world: world, dt: dt) { landed.append(i) }
        }
        for i in landed.reversed() {
            if drops[i].isLoose || !settings.isOn || drops[i].kind != settings.kind {
                drops.swapAt(i, drops.count - 1)
                drops.removeLast()
            } else {
                drops[i] = fresh(over: world.screens[drops[i].home].frame, home: drops[i].home, above: 60, isPond: isPond)
            }
        }
        settleSnow(world: world, movers: movers, dt: dt)
        stirLeaves(world: world, movers: movers, dt: dt)

        for i in splashes.indices {
            splashes[i].age += dt
            splashes[i].velocity.y += 900 * dt
            splashes[i].position.x += splashes[i].velocity.x * dt
            splashes[i].position.y += splashes[i].velocity.y * dt
        }
        splashes.removeAll { $0.age >= Splash.duration }
        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }
    }

    /// A click sends a puff of air out from `point`.
    public mutating func puff(at point: CGPoint) {
        for i in drops.indices {
            let push = Self.push(from: point, to: drops[i].position, reach: 190)
            drops[i].velocity.x += push.x * 520
            drops[i].velocity.y += push.y * 520
        }
        for i in leaves.indices.reversed() {
            let push = Self.push(from: point, to: leaves[i].position, reach: 190)
            if push != .zero { lift(i, velocity: CGPoint(x: push.x * 520, y: -abs(push.y) * 300 - 160)) }
        }
        for i in drifts.indices where abs(drifts[i].ledge.y - point.y) < 90 {
            scoop(from: i, over: drifts[i].cells(from: point.x - 60, to: point.x + 60), share: 0.7) { x in
                CGPoint(x: (x - point.x) * 4, y: -230)
            }
        }
    }

    private static func push(from center: CGPoint, to point: CGPoint, reach: Double) -> CGPoint {
        let dx = point.x - center.x, dy = point.y - center.y
        let distance = max(1, hypot(dx, dy)), near = 1 - distance / reach
        return near > 0 ? CGPoint(x: dx / distance * near, y: dy / distance * near) : .zero
    }

    private func home(of point: CGPoint) -> Int { frames.firstIndex { $0.contains(point) } ?? 0 }

    // MARK: - In the air

    private mutating func stock(_ screens: [CompanionWorld.Screen], isPond: Bool) {
        guard settings.isOn else { return }
        var counts = Array(repeating: 0, count: screens.count)
        for drop in drops where !drop.isLoose && drop.kind == settings.kind { counts[drop.home] += 1 }
        for (home, screen) in screens.enumerated() {
            let frame = screen.frame
            let area = Double(frame.width * frame.height)
            let share = Double(Self.maxDrops) / Double(screens.count)
            let wanted = Int(min(share, area / settings.kind.room * settings.amount))
            // Fades in from the top rather than hanging in the air at once
            for _ in counts[home]..<max(counts[home], wanted) {
                drops.append(fresh(over: frame, home: home, above: frame.height, isPond: isPond))
            }
            var extra = counts[home] - wanted
            if extra > 0 {
                // Fewer are wanted: some of them will not come round again
                for i in drops.indices where extra > 0 && drops[i].home == home && !drops[i].isLoose && drops[i].kind == settings.kind {
                    drops[i].isLoose = true
                    extra -= 1
                }
            }
        }
    }

    private mutating func fresh(over frame: CGRect, home: Int, above: Double, isPond: Bool) -> Drop {
        let depth = rng.nextDouble()
        let kind = settings.kind
        let size: Double = switch kind {
        case .snow: 1.3 + depth * depth * 3.1
        case .rain: 0.7 + depth * 0.9
        case .leaves: 8 + depth * 7
        }
        var drop = Drop(kind: kind, position: CGPoint(x: frame.minX + rng.nextDouble() * frame.width,
                                                      y: frame.minY - 12 - rng.nextDouble() * above),
                        size: size, depth: depth, angle: rng.nextDouble(in: -1.2...1.2), look: rng.nextInt(in: 0...4),
                        phase: rng.nextDouble(in: 0...(2 * .pi)), home: home)
        drop.velocity.y = Self.fall(of: drop)
        if kind == .leaves { drop.spin = rng.nextDouble(in: -2...2) }
        if kind == .rain, isPond { drop.surface = frame.minY + rng.nextDouble(in: 0.02...0.99) * frame.height }
        return drop
    }

    /// The speed a piece falls at in still air.
    private static func fall(of drop: Drop) -> Double {
        switch drop.kind {
        case .snow: 38 + drop.size * 15
        case .rain: 820 + drop.depth * 420
        case .leaves: 60
        }
    }

    /// Moves a piece on. True when it landed or left.
    private mutating func advance(_ i: Int, world: CompanionWorld, dt: Double) -> Bool {
        var drop = drops[i]
        let air = world.air(at: drop.position)
        let start = drop.position
        drop.phase += dt * (1.1 + drop.depth)
        switch drop.kind {
        case .snow:
            // All drag: it goes where the air goes, swaying as it sinks. Clumps fall harder.
            let grip = 1 - exp(-dt * (drop.isLoose ? 1.6 : 3.2))
            let sway = sin(drop.phase) * 16 + sin(drop.phase * 2.3) * 7
            let sink = Self.fall(of: drop) + (drop.isLoose ? 170 : 0)
            drop.velocity.x += (air.x * (0.65 + 0.35 * drop.depth) + sway - drop.velocity.x) * grip
            drop.velocity.y += (sink + air.y - drop.velocity.y) * grip
        case .rain:
            // Heavy for its size: it leans with the wind but keeps falling
            drop.velocity.x += (air.x * 1.25 - drop.velocity.x) * (1 - exp(-dt * 2.2))
            drop.velocity.y += (Self.fall(of: drop) - drop.velocity.y) * (1 - exp(-dt * 4))
        case .leaves:
            flutter(&drop, air: air, dt: dt)
        }
        drop.position.x += drop.velocity.x * dt
        drop.position.y += drop.velocity.y * dt

        let frame = world.screens[drop.home].frame
        if let surface = drop.surface, drop.position.y >= surface {
            ripples.append(CompanionRipple(center: CGPoint(x: drop.position.x, y: surface), duration: 0.8,
                                           maxRadius: 10 + drop.depth * 16, tint: .water))
            if ripples.count > 90 { ripples.removeFirst(ripples.count - 90) }
            drops[i] = drop
            return true
        }
        if drop.surface == nil, drop.velocity.y > 0, let hit = landing(from: start, to: drop.position, past: drop.shaken) {
            drop.position = CGPoint(x: drop.position.x, y: hit.y)
            settle(drop, on: hit)
            drops[i] = drop
            return true
        }
        // Blown off one side, it comes in at the other
        if drop.position.x < frame.minX - 20 { drop.position.x += frame.width + 40 }
        if drop.position.x > frame.maxX + 20 { drop.position.x -= frame.width + 40 }
        drops[i] = drop
        return drop.position.y > frame.maxY + 20
    }

    /// A leaf is a flat plate: the air resists it far more broadside than edge on, and pushes
    /// ahead of its middle, so it slides, stalls, swings back and now and then tumbles.
    private func flutter(_ leaf: inout Drop, air: CGPoint, dt: Double) {
        let edge = CGPoint(x: cos(leaf.angle), y: sin(leaf.angle)), face = CGPoint(x: -edge.y, y: edge.x)
        let relative = CGPoint(x: leaf.velocity.x - air.x, y: leaf.velocity.y - air.y)
        var along = relative.x * edge.x + relative.y * edge.y
        var across = relative.x * face.x + relative.y * face.y
        let gravity = 300.0
        along = (along + gravity * edge.y * dt) * exp(-0.9 * dt)
        across = (across + gravity * face.y * dt) * exp(-5.2 * dt)
        leaf.velocity = CGPoint(x: air.x + edge.x * along + face.x * across, y: air.y + edge.y * along + face.y * across)
        leaf.spin += (-along * across * 0.0016 + sin(leaf.phase * 1.7) * 1.1) * dt * (0.7 + leaf.depth * 0.6)
        leaf.spin *= exp(-0.9 * dt)
        leaf.spin = min(9, max(-9, leaf.spin))
        leaf.angle += leaf.spin * dt
    }

    private func landing(from start: CGPoint, to end: CGPoint, past window: UInt32?) -> CompanionLedge? {
        var hit: CompanionLedge?
        for ledge in ledges where ledge.id != window && ledge.y >= start.y && ledge.y < end.y && ledge.spans(end.x) && ledge.y < hit?.y ?? .infinity {
            hit = ledge
        }
        return hit
    }

    private mutating func settle(_ drop: Drop, on ledge: CompanionLedge) {
        switch drop.kind {
        case .snow:
            if let i = drifts.firstIndex(where: { $0.ledge == ledge }) {
                drifts[i].add(drop.size * drop.size * 1.1, at: drop.position.x)
            }
        case .rain:
            guard splashes.count < 260 else { return }
            for side in [-1.0, 0.25, 1.0] {
                splashes.append(Splash(position: CGPoint(x: drop.position.x, y: ledge.y - 1), velocity: CGPoint(
                    x: side * (30 + 50 * rng.nextDouble()) + drop.velocity.x * 0.12,
                    y: -(70 + 110 * rng.nextDouble()) * (0.6 + 0.4 * drop.depth))))
            }
        case .leaves:
            leaves.append(Leaf(position: drop.position, angle: drop.angle.remainder(dividingBy: .pi) * 0.16, size: drop.size,
                               look: drop.look, ledge: ledge.id, stay: 24 + 22 * rng.nextDouble()))
            if leaves.count > 90 { leaves.removeFirst() }
        }
    }

    // MARK: - On the ledges

    /// Windows move, open and close. Snow stays with a window that is nudged and falls off one
    /// that is moved or gone; leaves fall with it.
    private mutating func follow(_ now: [CompanionLedge]) {
        guard now != ledges else { return }
        ledges = now
        var old = drifts
        var next: [Drift] = []
        for ledge in now {
            var drift = Drift(on: ledge)
            // One window's ledge can be cut into several pieces by those in front of it
            for i in old.indices where old[i].ledge.id == ledge.id && (ledge.id != 0 || old[i].ledge.anchor == ledge.anchor) {
                let dx = ledge.anchor.x - old[i].ledge.anchor.x, dy = ledge.anchor.y - old[i].ledge.anchor.y
                guard hypot(dx, dy) < 5 || ledge.id == 0 else { continue }
                for cell in old[i].heights.indices where ledge.spans(old[i].x(cell) + dx) && old[i].heights[cell] > 0 {
                    let to = min(drift.heights.count - 1, Int((old[i].x(cell) + dx - ledge.minX) / Drift.cell))
                    drift.heights[to] = max(drift.heights[to], old[i].heights[cell])
                    old[i].heights[cell] = 0
                }
            }
            next.append(drift)
        }
        drifts = old
        for i in drifts.indices where drifts[i].deepest > 1 {
            let window = drifts[i].isFloor ? nil : drifts[i].ledge.id
            scoop(from: i, over: drifts[i].heights.indices, share: 1, past: window) { _ in CGPoint(x: 0, y: 20) }
        }
        drifts = next.filter { settings.kind == .snow && settings.isOn || $0.deepest > 0 }

        for i in leaves.indices.reversed() where !now.contains(where: {
            $0.id == leaves[i].ledge && $0.spans(leaves[i].position.x) && abs($0.y - leaves[i].position.y) < 3
        }) {
            lift(i, velocity: CGPoint(x: 0, y: 10))
        }
    }

    /// Takes snow off a ledge and lets it fall as clumps with the given velocities.
    private mutating func scoop(from i: Int, over cells: Range<Int>, share: Double, past window: UInt32? = nil,
                                velocity: (CGFloat) -> CGPoint) {
        let y = drifts[i].ledge.y
        let home = home(of: CGPoint(x: drifts[i].x(cells.lowerBound), y: y - 1))
        // A clump for every few cells, as big as the snow it is made of
        for first in stride(from: cells.lowerBound, to: cells.upperBound, by: 4) {
            let chunk = first..<min(first + 4, cells.upperBound)
            let volume = chunk.reduce(0) { $0 + drifts[i].heights[$1] * share } * Drift.cell
            for cell in chunk { drifts[i].heights[cell] *= 1 - share }
            guard volume > 4, drops.count < Self.maxDrops + 300 else { continue }
            let size = min(6, (volume / 1.1).squareRoot())
            let x = drifts[i].x(first) + rng.nextDouble(in: 0...Drift.cell * 4)
            var clump = Drop(kind: .snow, position: CGPoint(x: x, y: y - rng.nextDouble(in: 1...8)), size: size, depth: 1,
                             angle: 0, look: 0, phase: rng.nextDouble(in: 0...6), home: home, isLoose: true)
            clump.shaken = window
            clump.velocity = velocity(x)
            clump.velocity.x += rng.nextDouble(in: -30...30)
            clump.velocity.y += rng.nextDouble(in: -25...25)
            drops.append(clump)
        }
    }

    private mutating func settleSnow(world: CompanionWorld, movers: [WeatherMover], dt: Double) {
        let snows = settings.isOn && settings.kind == .snow
        if snows, drifts.count < ledges.count {
            // Some melted away before it began to snow again
            drifts = ledges.map { ledge in drifts.first { $0.ledge == ledge } ?? Drift(on: ledge) }
        }
        for i in drifts.indices {
            guard drifts[i].deepest > 0 else { continue }
            let middle = CGPoint(x: (drifts[i].ledge.minX + drifts[i].ledge.maxX) / 2, y: drifts[i].ledge.y)
            guard !world.isFrozen(CGPoint(x: middle.x, y: middle.y - 1)) else { continue }
            drifts[i].settle(dt: dt, wind: wind.velocity(at: middle).x, melts: !snows)
            for body in movers {
                // Run through or landed in, powder flies
                let reaches = body.position.y < drifts[i].ledge.y && body.position.y + body.radius > drifts[i].ledge.y - 6
                let speed = hypot(body.velocity.x, body.velocity.y)
                if reaches, speed > 260, drifts[i].height(at: body.position.x) > 3 {
                    let cells = drifts[i].cells(from: body.position.x - body.radius * 0.5, to: body.position.x + body.radius * 0.5)
                    scoop(from: i, over: cells, share: 0.6) { _ in
                        CGPoint(x: body.velocity.x * 0.35, y: -min(260, speed * 0.4))
                    }
                }
                drifts[i].press(under: body)
            }
            // A pointer swept along the ledge brushes it off
            if let pointer = world.pointer, pointer.speed > 420, abs(pointer.position.y - drifts[i].ledge.y + 8) < 26 {
                let cells = drifts[i].cells(from: pointer.position.x - 16, to: pointer.position.x + 16)
                scoop(from: i, over: cells, share: 0.85) { _ in CGPoint(x: pointer.velocity.x * 0.3, y: -120) }
            }
        }
        if !snows { drifts.removeAll { $0.deepest <= 0 } }
    }

    private mutating func stirLeaves(world: CompanionWorld, movers: [WeatherMover], dt: Double) {
        for i in leaves.indices.reversed() {
            guard !world.isFrozen(leaves[i].position) else { continue }
            leaves[i].age += dt
            if leaves[i].age >= leaves[i].stay {
                leaves.remove(at: i)
                continue
            }
            let spot = leaves[i].position
            let air = world.air(at: spot)
            // Lying flat, it takes a gust to get under it; each leaf gives way at its own
            let holds = 270 + Double(leaves[i].look) * 45 - leaves[i].size * 3
            if hypot(air.x, air.y) > holds {
                lift(i, velocity: CGPoint(x: air.x * 0.6, y: -90 - abs(air.x) * 0.25))
                continue
            }
            if let body = movers.first(where: {
                hypot($0.velocity.x, $0.velocity.y) > 130 && hypot($0.position.x - spot.x, $0.position.y - spot.y) < $0.radius + 14
            }) {
                lift(i, velocity: CGPoint(x: body.velocity.x * 0.45, y: -110 - 90 * rng.nextDouble()))
            }
        }
    }

    /// A lying leaf takes to the air again.
    private mutating func lift(_ i: Int, velocity: CGPoint) {
        let leaf = leaves.remove(at: i)
        var drop = Drop(kind: .leaves, position: CGPoint(x: leaf.position.x, y: leaf.position.y - 2), size: leaf.size,
                        depth: (leaf.size - 8) / 7, angle: leaf.angle, look: leaf.look, phase: rng.nextDouble(in: 0...6),
                        home: home(of: leaf.position), isLoose: true)
        drop.velocity = velocity
        drop.spin = rng.nextDouble(in: -5...5)
        drops.append(drop)
    }
}
