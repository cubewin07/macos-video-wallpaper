import CoreGraphics
import Foundation

/// One round part of a creature, as toys run into it.
public struct CompanionBody: Equatable, Sendable {
    /// The creature's number within its companion.
    public var number: Int
    public var position: CGPoint
    public var velocity: CGPoint
    public var radius: Double
    /// Against a beach ball.
    public var mass: Double
    /// Set while it plays: the speed a toy leaves with when it is batted.
    public var bat: Double?

    public init(number: Int, position: CGPoint, velocity: CGPoint, radius: Double, mass: Double, bat: Double? = nil) {
        self.number = number
        self.position = position
        self.velocity = velocity
        self.radius = radius
        self.mass = mass
        self.bat = bat
    }
}

/// A toy as the creatures see it.
public struct ToySight: Equatable, Sendable {
    public var position: CGPoint
    public var velocity: CGPoint
    public var radius: Double
    public var isHeld: Bool
    /// Just thrown or tapped by the user, and still going.
    public var isTossed = false

    public var speed: Double { hypot(velocity.x, velocity.y) }
}

/// The toys on one desk: circles with spin that fall, roll, bounce off windows, walls, creatures
/// and each other.
public struct ToyBox: Equatable, Sendable {
    /// What the desk is, which follows from who lives on it.
    public enum Medium: Equatable, Sendable {
        /// Seen from the side: toys fall to the floor.
        case air
        /// Seen from above, on a pond or an open floor: toys drift or slide to a stop.
        case flat(drag: Double)
    }

    /// A window as the toys feel it. Windows are read a few times a second; this one glides from
    /// reading to reading, so a dragged window carries and bats toys at the speed it really has.
    private struct Slab: Equatable, Sendable {
        var id: UInt32
        var low: CGPoint
        var high: CGPoint
        var lowSpeed = CGPoint.zero
        var highSpeed = CGPoint.zero

        init(id: UInt32, rect: CGRect) {
            self.id = id
            low = rect.origin
            high = CGPoint(x: rect.maxX, y: rect.maxY)
        }

        mutating func glide(to rect: CGRect, dt: Double) {
            let jump = max(abs(rect.minX - low.x), abs(rect.minY - low.y))
            guard jump < 400 else {
                self = Slab(id: id, rect: rect)
                return
            }
            let share = 1 - exp(-dt * 16)
            func ease(_ value: inout CGFloat, _ speed: inout CGFloat, _ target: CGFloat) {
                let step = (target - value) * share
                value += step
                speed = min(2200, max(-2200, step / dt))
            }
            ease(&low.x, &lowSpeed.x, rect.minX)
            ease(&low.y, &lowSpeed.y, rect.minY)
            ease(&high.x, &highSpeed.x, rect.maxX)
            ease(&high.y, &highSpeed.y, rect.maxY)
        }

        /// The way out for a circle that overlaps it.
        func contact(_ center: CGPoint, _ radius: Double) -> (normal: CGVector, depth: Double, surface: CGPoint)? {
            let near = CGPoint(x: min(max(center.x, low.x), high.x), y: min(max(center.y, low.y), high.y))
            let dx = center.x - near.x, dy = center.y - near.y
            let distance = hypot(dx, dy)
            let sideways = (lowSpeed.x + highSpeed.x) / 2, upright = (lowSpeed.y + highSpeed.y) / 2
            if distance > 0.001 {
                guard distance < radius else { return nil }
                return (CGVector(dx: dx / distance, dy: dy / distance), radius - distance,
                        CGPoint(x: dx == 0 ? sideways : dx < 0 ? lowSpeed.x : highSpeed.x,
                                y: dy == 0 ? upright : dy < 0 ? lowSpeed.y : highSpeed.y))
            }
            guard center.x > low.x, center.x < high.x, center.y > low.y, center.y < high.y else { return nil }
            let exits = [
                (center.x - low.x, CGVector(dx: -1, dy: 0), CGPoint(x: lowSpeed.x, y: upright)),
                (high.x - center.x, CGVector(dx: 1, dy: 0), CGPoint(x: highSpeed.x, y: upright)),
                (center.y - low.y, CGVector(dx: 0, dy: -1), CGPoint(x: sideways, y: lowSpeed.y)),
                (high.y - center.y, CGVector(dx: 0, dy: 1), CGPoint(x: sideways, y: highSpeed.y)),
            ]
            return exits.min { $0.0 < $1.0 }.map { ($0.1, $0.0 + radius, $0.2) }
        }
    }

    public private(set) var toys: [DeskToy] = []
    public private(set) var ripples: [CompanionRipple] = []
    public private(set) var particles: [CompanionParticle] = []
    public var hold: CompanionHold?
    public var gravity = 1.0
    private var scale = 1.0
    private var slabs: [Slab] = []
    private var time = 0.0

    /// Room kept under the top edge, where the menu bar is.
    static let ceiling: CGFloat = 32
    static let maxSpeed = 2400.0

    public init() {}

    init(toys: [DeskToy]) { self.toys = toys }

    public var isEmpty: Bool { toys.isEmpty }
    /// No toys out, and nothing left of the ones that were.
    public var isIdle: Bool { toys.isEmpty && ripples.isEmpty && particles.isEmpty }

    public var sights: [ToySight] {
        toys.indices.filter { toys[$0].isOut && toys[$0].hidden == 0 }.map {
            ToySight(position: toys[$0].position, velocity: toys[$0].velocity, radius: toys[$0].radius,
                     isHeld: hold?.index == $0, isTossed: toys[$0].isTossed)
        }
    }

    /// Takes out what is missing, dropping it in from above, and puts away what is not wanted.
    public mutating func stock(_ settings: DeskToys, in frames: [CGRect]) {
        gravity = settings.gravity
        if settings.scale != scale {
            scale = settings.scale
            let kept = toys
            hold = nil
            toys = kept.map { old in
                var toy = DeskToy(kind: old.kind, position: old.position, scale: scale)
                toy.velocity = old.velocity
                return toy
            }
        }
        let wanted = settings.isOn ? settings.kinds : []
        guard toys.map(\.kind) != wanted else { return }
        let held = hold.map { (toys[$0.index].kind, $0.target) }
        hold = nil
        toys = wanted.enumerated().compactMap { index, kind in
            if let old = toys.first(where: { $0.kind == kind }) { return old }
            guard let frame = frames.first else { return nil }
            let share = 0.3 + 0.4 * Double(index) / Double(max(1, wanted.count - 1))
            var toy = DeskToy(kind: kind, position: CGPoint(x: frame.minX + frame.width * share,
                                                            y: frame.minY + frame.height * 0.22), scale: scale)
            toy.spin = index % 2 == 0 ? 3 : -3
            return toy
        }
        if let held, let index = toys.firstIndex(where: { $0.kind == held.0 }) {
            hold = CompanionHold(index: index, target: held.1)
        }
    }

    // MARK: - In the hand

    public func grabbable(at point: CGPoint) -> Int? {
        toys.indices.filter { toys[$0].isOut }
            .map { ($0, hypot(toys[$0].position.x - point.x, toys[$0].position.y - point.y) - toys[$0].radius) }
            .filter { $0.1 < 8 }
            .min { $0.1 < $1.1 }?.0
    }

    public mutating func grab(_ index: Int, at point: CGPoint) {
        guard toys.indices.contains(index), toys[index].isOut else { return }
        hold = CompanionHold(index: index, target: point)
        toys[index].behind = []
    }

    public mutating func release(velocity: CGPoint) {
        guard let index = hold?.index, toys.indices.contains(index) else { return }
        hold = nil
        toys[index].velocity = CompanionHold.clamped(velocity)
        toys[index].isTossed = toys[index].speed > 250
        // A flick rolls off the fingers: thrown forward it turns backward
        toys[index].spin -= toys[index].velocity.x / max(1, toys[index].radius) * 0.35
    }

    /// Clicking a balloon pops it; the others are tapped up into the air.
    public mutating func handleClick(on index: Int, at point: CGPoint, medium: Medium) {
        guard toys.indices.contains(index), toys[index].isOut else { return }
        let toy = toys[index]
        if toy.kind == .balloon {
            pop(index)
            return
        }
        let side = max(-1, min(1, (toy.position.x - point.x) / max(1, toy.radius)))
        if medium == .air {
            toys[index].velocity = CGPoint(x: toy.velocity.x * 0.4 + side * 420,
                                           y: -760 * min(1, gravity.squareRoot() + 0.15))
        } else {
            let up = max(-1, min(1, (toy.position.y - point.y) / max(1, toy.radius)))
            let away = max(0.2, hypot(side, up))
            toys[index].velocity = CGPoint(x: side / away * 420, y: up / away * 420)
        }
        toys[index].isTossed = true
        toys[index].spin += side * 12
        toys[index].jolt(500, normal: CGVector(dx: side, dy: -1))
        ripples.append(CompanionRipple(center: point, duration: 0.5, maxRadius: toy.radius * 1.6, tint: .gold))
    }

    private mutating func pop(_ index: Int) {
        let toy = toys[index]
        if hold?.index == index { hold = nil }
        toys[index].popped = 3
        toys[index].inflation = 0
        toys[index].velocity = .zero
        ripples.append(CompanionRipple(center: toy.position, duration: 0.45, maxRadius: toy.radius * 3.2, tint: .rose))
        for i in 0..<12 {
            let angle = Double(i) / 12 * 2 * .pi
            let speed = 150 + 110 * Double((i * 5) % 4) / 3
            particles.append(CompanionParticle(position: toy.position,
                                               velocity: CGPoint(x: cos(angle) * speed, y: sin(angle) * speed),
                                               duration: 1.1, size: 11, kind: .petal))
        }
        // The bang shoves whatever is near
        for i in toys.indices where i != index && toys[i].isOut {
            let dx = toys[i].position.x - toy.position.x, dy = toys[i].position.y - toy.position.y
            let distance = max(1, hypot(dx, dy)), near = 1 - distance / 260
            guard near > 0 else { continue }
            toys[i].velocity.x += dx / distance * near * 700 / toys[i].kind.mass
            toys[i].velocity.y += dy / distance * near * 700 / toys[i].kind.mass
        }
    }

    // MARK: - Motion

    /// Moves everything on by `dt`. Returns how much the toys changed the velocity of each body
    /// they ran into, by its place in `bodies`.
    public mutating func step(dt rawDt: Double, world: CompanionWorld, medium: Medium, bodies: [CompanionBody] = [],
                              shove: [CompanionRipple] = []) -> [(body: Int, change: CGPoint)] {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0, !isIdle else { return [] }
        time += dt
        glideWindows(world, dt: dt)
        var knocks: [(body: Int, change: CGPoint)] = []

        for i in toys.indices {
            if !toys[i].isOut {
                toys[i].popped -= dt
                if toys[i].isOut { returnToSight(i, world: world, medium: medium) }
                continue
            }
            toys[i].inflation = min(1, toys[i].inflation + dt * 1.6)
            if hold?.index == i {
                carry(i, dt: dt)
            } else {
                guard !world.isFrozen(toys[i].position) else { continue }
                toys[i].isTouching = false
                applyForces(to: i, world: world, medium: medium, shove: shove, dt: dt)
                toys[i].position.x += toys[i].velocity.x * dt
                toys[i].position.y += toys[i].velocity.y * dt
                strikeWindows(i, dt: dt)
                keepOnScreen(i, world: world, medium: medium, dt: dt)
                if toys[i].isTouching, toys[i].speed < 120 { toys[i].isTossed = false }
                hideIfSwallowed(i, world: world, medium: medium, dt: dt)
            }
            knocks += strikeBodies(i, bodies: bodies, medium: medium, world: world)
            toys[i].settleShape(dt: dt)
        }
        for a in toys.indices {
            for b in toys.indices where b > a { knock(a, b) }
        }
        for i in toys.indices where toys[i].isOut { trailCord(of: i, world: world, medium: medium, dt: dt) }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }
        for i in particles.indices { particles[i].advance(dt: dt, drag: 2.4, gravity: 120) }
        particles.removeAll { $0.age >= $0.duration }
        if particles.count > 60 { particles.removeFirst(particles.count - 60) }
        return knocks
    }

    private mutating func glideWindows(_ world: CompanionWorld, dt: Double) {
        guard world.isSolid else {
            slabs = []
            return
        }
        // A window across two monitors is there once per monitor, always in the same order
        var left = slabs
        slabs = zip(world.windowIDs, world.obstacles).map { id, rect in
            guard let old = left.firstIndex(where: { $0.id == id }) else { return Slab(id: id, rect: rect) }
            var slab = left.remove(at: old)
            slab.glide(to: rect, dt: dt)
            return slab
        }
    }

    private mutating func carry(_ i: Int, dt: Double) {
        guard let hold else { return }
        var toy = toys[i]
        let before = toy.velocity.x
        hold.follow(&toy.position, &toy.velocity, dt: dt)
        // Swings a little as the hand changes speed, and settles
        let pull = (toy.velocity.x - before) / dt
        let upright = toy.angle.remainder(dividingBy: 2 * .pi)
        toy.spin += (min(5000, max(-5000, pull)) * 0.006 - upright * 40) * dt
        toy.spin *= exp(-5 * dt)
        toys[i] = toy
    }

    private mutating func applyForces(to i: Int, world: CompanionWorld, medium: Medium, shove: [CompanionRipple],
                                      dt: Double) {
        let toy = toys[i]
        let push = shove.shove(at: toy.position, dt: dt)
        toys[i].velocity.x += push.x
        toys[i].velocity.y += push.y
        let air = shelteredAir(around: toy, world: world)
        switch medium {
        case .flat(let drag):
            // Drifts with the water, turning lazily as it goes
            let flow = CGPoint(x: sin(time * 0.31 + Double(i) * 2) * 14 + air.x * 0.5,
                               y: cos(time * 0.23 + Double(i) * 3) * 11 + air.y * 0.5)
            let keep = exp(-drag * dt)
            toys[i].velocity.x = flow.x + (toy.velocity.x - flow.x) * keep
            toys[i].velocity.y = flow.y + (toy.velocity.y - flow.y) * keep
            toys[i].spin *= exp(-0.8 * dt)
        case .air:
            let weight = FoxCompanion.leapGravity * gravity
            // Drag acts on the motion through the air, so wind carries light toys along
            let relative = CGPoint(x: toy.velocity.x - air.x, y: toy.velocity.y - air.y)
            let through = hypot(relative.x, relative.y)
            let terminal = toy.kind.terminalSpeed
            let loss = min(0.5, FoxCompanion.leapGravity * through / (terminal * terminal) * dt)
            toys[i].velocity.x -= relative.x * loss
            toys[i].velocity.y -= relative.y * loss
            // Spin bends the flight: backspin lifts, topspin dives
            if !toy.isTouching, toy.kind != .balloon {
                let bend = 0.05 * toy.spin * dt
                toys[i].velocity.x -= relative.y * bend
                toys[i].velocity.y += relative.x * bend
            }
            if toy.kind == .balloon {
                // Lifted toward the height it hangs at, with a slow bob
                let region = world.region(of: toy.position)
                let level = region.minY + region.height * (0.22 + 0.05 * sin(time * 0.5))
                toys[i].velocity.y += max(-200, min(140, (level - toy.position.y) * 1.2)) * dt
                // and drawn back from the sides, so no wind keeps it against one
                toys[i].velocity.x += (sin(time * 0.37) * 12 + (region.midX - toy.position.x) / region.width * 90) * dt
                let still = exp(-0.9 * dt)
                toys[i].velocity.x = air.x + (toys[i].velocity.x - air.x) * still
                toys[i].velocity.y = air.y + (toys[i].velocity.y - air.y) * still
                // Hangs below its lift, so it leans into its way and rights itself
                let lean = max(-0.5, min(0.5, toy.velocity.x / 700))
                let tilt = toy.angle.remainder(dividingBy: 2 * .pi)
                toys[i].spin += ((lean - tilt) * 30 - toy.spin * 5) * dt
            } else {
                toys[i].velocity.y += weight * dt
            }
        }
        let speed = toys[i].speed
        if speed > Self.maxSpeed {
            toys[i].velocity.x *= Self.maxSpeed / speed
            toys[i].velocity.y *= Self.maxSpeed / speed
        }
    }

    /// The wind dies down before a wall it cannot blow through, and close to the ground.
    private func shelteredAir(around toy: DeskToy, world: CompanionWorld) -> CGPoint {
        let wind = world.wind.velocity(at: toy.position), all = world.air(at: toy.position)
        let region = world.region(of: toy.position), edge: CompanionWorld.Edge = wind.x > 0 ? .right : .left
        var share = toy.isTouching ? 0.5 : 1.0
        if !world.isOpen(edge, of: region, at: toy.position) {
            let room = wind.x > 0 ? region.maxX - toy.position.x : toy.position.x - region.minX
            share *= min(1, max(0, (room - toy.radius) / 260))
        }
        return CGPoint(x: all.x - wind.x * (1 - share), y: all.y - wind.y * (1 - share))
    }

    private mutating func strikeWindows(_ i: Int, dt: Double) {
        let toy = toys[i]
        if !toy.behind.isEmpty {
            toys[i].behind.formIntersection(slabs.filter { $0.contact(toy.position, toy.radius) != nil }.map(\.id))
        }
        // Twice, so a corner between two windows holds
        for _ in 0..<2 {
            for slab in slabs where !toys[i].behind.contains(slab.id) {
                guard let hit = slab.contact(toys[i].position, toys[i].radius) else { continue }
                if hit.depth > toys[i].radius * 2 {
                    // A window opened over it rather than running into it
                    toys[i].behind.insert(slab.id)
                    continue
                }
                let speed = toys[i].strike(normal: hit.normal, depth: hit.depth, surface: hit.surface, dt: dt)
                puff(i, speed: speed, normal: hit.normal)
            }
        }
    }

    /// The bottom a toy stands on, and the walls of the desk. It rolls on to the next monitor
    /// unless that one's floor is a step up.
    private mutating func keepOnScreen(_ i: Int, world: CompanionWorld, medium: Medium, dt: Double) {
        let position = toys[i].position, radius = toys[i].radius
        let region = world.region(of: position)
        let floor = medium == .air ? world.floor(of: region) : region.maxY
        func isOpen(_ edge: CompanionWorld.Edge) -> Bool {
            guard world.isOpen(edge, of: region, at: position) else { return false }
            guard medium == .air, edge == .left || edge == .right else { return true }
            let next = world.region(of: CGPoint(x: edge == .left ? region.minX - 4 : region.maxX + 4, y: position.y))
            return world.floor(of: next) >= position.y
        }
        func wall(_ depth: Double, _ normal: CGVector) {
            let speed = toys[i].strike(normal: normal, depth: depth, dt: dt)
            puff(i, speed: speed, normal: normal)
        }
        if position.x - radius < region.minX, !isOpen(.left) {
            wall(region.minX + radius - position.x, CGVector(dx: 1, dy: 0))
        } else if position.x + radius > region.maxX, !isOpen(.right) {
            wall(position.x + radius - region.maxX, CGVector(dx: -1, dy: 0))
        }
        if position.y + radius > floor, medium == .air || !isOpen(.bottom) {
            wall(position.y + radius - floor, CGVector(dx: 0, dy: -1))
        } else if position.y - radius < region.minY + Self.ceiling, !isOpen(.top) {
            wall(region.minY + Self.ceiling + radius - position.y, CGVector(dx: 0, dy: 1))
        }
    }

    /// Squeezed between a window and the edge of the desk, it slips behind the window. After a
    /// while out of sight it is dropped in again where it can be seen.
    private mutating func hideIfSwallowed(_ i: Int, world: CompanionWorld, medium: Medium, dt: Double) {
        for slab in slabs where !toys[i].behind.contains(slab.id) {
            if let left = slab.contact(toys[i].position, toys[i].radius), left.depth > toys[i].radius * 0.5 {
                toys[i].behind.insert(slab.id)
            }
        }
        let toy = toys[i]
        let covered = !toy.behind.isEmpty && slabs.contains {
            toy.behind.contains($0.id) && ($0.contact(toy.position, 0)?.depth ?? 0) > toy.radius * 0.5
        }
        toys[i].hidden = covered ? toys[i].hidden + dt : 0
        if toys[i].hidden > 6 { returnToSight(i, world: world, medium: medium) }
    }

    private mutating func returnToSight(_ i: Int, world: CompanionWorld, medium: Medium) {
        toys[i].hidden = 0
        let region = world.region(of: toys[i].position)
        let radius = toys[i].radius
        let y = medium == .air && toys[i].kind != .balloon ? region.minY + Self.ceiling + radius * 2 : region.midY
        let from = toys[i].position.x
        let spots = stride(from: region.minX + radius * 2, to: region.maxX - radius * 2, by: max(20, radius))
            .map { CGPoint(x: $0, y: y) }
            .filter { spot in !world.obstacles.contains { $0.insetBy(dx: -radius, dy: -radius).contains(spot) } }
        guard let spot = spots.min(by: { abs($0.x - from) < abs($1.x - from) }) else { return }
        let offset = CGPoint(x: spot.x - from, y: spot.y - toys[i].position.y)
        toys[i].cord?.shift(by: offset)
        toys[i].position = spot
        toys[i].velocity = .zero
        toys[i].behind = []
    }

    /// Two toys trade the speed driving them together, by their masses.
    private mutating func knock(_ a: Int, _ b: Int) {
        guard toys[a].isOut, toys[b].isOut else { return }
        let dx = toys[b].position.x - toys[a].position.x, dy = toys[b].position.y - toys[a].position.y
        let distance = max(0.001, hypot(dx, dy)), overlap = toys[a].radius + toys[b].radius - distance
        guard overlap > 0 else { return }
        let n = CGVector(dx: dx / distance, dy: dy / distance)
        // One in the hand is not budged
        let giveA = hold?.index == a ? 0 : 1 / toys[a].kind.mass
        let giveB = hold?.index == b ? 0 : 1 / toys[b].kind.mass
        let total = giveA + giveB
        guard total > 0 else { return }
        toys[a].position.x -= n.dx * overlap * giveA / total
        toys[a].position.y -= n.dy * overlap * giveA / total
        toys[b].position.x += n.dx * overlap * giveB / total
        toys[b].position.y += n.dy * overlap * giveB / total
        let closing = (toys[b].velocity.x - toys[a].velocity.x) * n.dx + (toys[b].velocity.y - toys[a].velocity.y) * n.dy
        guard closing < 0 else { return }
        let bounce = closing < -60 ? min(toys[a].kind.restitution, toys[b].kind.restitution) + 0.15 : 0
        let impulse = -(1 + bounce) * closing / total
        // Their rims rub, which sets both turning
        let along = CGVector(dx: -n.dy, dy: n.dx)
        let rub = (toys[b].velocity.x - toys[a].velocity.x) * along.dx + (toys[b].velocity.y - toys[a].velocity.y) * along.dy
            - toys[b].spin * toys[b].radius - toys[a].spin * toys[a].radius
        let grip = max(-0.3 * impulse, min(0.3 * impulse, -rub * 0.4 / total))
        for (i, side, give) in [(a, -1.0, giveA), (b, 1.0, giveB)] {
            toys[i].velocity.x += (n.dx * impulse + along.dx * grip) * side * give
            toys[i].velocity.y += (n.dy * impulse + along.dy * grip) * side * give
            toys[i].spin -= 1.5 * grip * give / max(1, toys[i].radius)
            toys[i].jolt(-closing, normal: n)
        }
    }

    private mutating func strikeBodies(_ i: Int, bodies: [CompanionBody], medium: Medium, world: CompanionWorld)
        -> [(body: Int, change: CGPoint)] {
        var knocks: [(body: Int, change: CGPoint)] = []
        for (index, body) in bodies.enumerated() {
            let dx = toys[i].position.x - body.position.x, dy = toys[i].position.y - body.position.y
            let distance = max(0.001, hypot(dx, dy)), overlap = toys[i].radius + body.radius - distance
            guard overlap > 0 else { continue }
            let n = CGVector(dx: dx / distance, dy: dy / distance)
            let closing = (toys[i].velocity.x - body.velocity.x) * n.dx + (toys[i].velocity.y - body.velocity.y) * n.dy
            let isHeld = hold?.index == i
            let mass = toys[i].kind.mass
            if closing < 0 {
                let bounce = closing < -60 ? toys[i].kind.restitution * 0.8 : 0
                // In the hand it hits as hard as the hand pushes
                let toyGive = isHeld ? 0 : 1 / mass, impulse = -(1 + bounce) * closing / (toyGive + 1 / body.mass)
                knocks.append((index, CGPoint(x: -n.dx * impulse / body.mass, y: -n.dy * impulse / body.mass)))
                toys[i].velocity.x += n.dx * impulse * toyGive
                toys[i].velocity.y += n.dy * impulse * toyGive
                toys[i].spin += (n.dx > 0 ? 1 : -1) * min(6, -closing / 120) * toyGive
                toys[i].jolt(-closing, normal: n)
            }
            guard !isHeld else { continue }
            // Eased out rather than put out, as fur and jelly give way
            toys[i].position.x += n.dx * overlap * 0.4
            toys[i].position.y += n.dy * overlap * 0.4
            if let bat = body.bat, closing < 40 {
                let speed = bat / mass.squareRoot()
                toys[i].isTossed = false
                if medium == .air {
                    // Away from whoever bats it, but not into a corner it would be stuck in
                    let region = world.region(of: toys[i].position)
                    var side = n.dx >= 0 ? 1.0 : -1.0
                    let room = side > 0 ? region.maxX - toys[i].position.x : toys[i].position.x - region.minX
                    if room < 180, !world.isOpen(side > 0 ? .right : .left, of: region, at: toys[i].position) { side = -side }
                    toys[i].velocity.x = side * min(speed, 700) * 0.62
                    toys[i].velocity.y = -speed * 0.85
                } else {
                    toys[i].velocity.x = n.dx * speed
                    toys[i].velocity.y = n.dy * speed
                }
                toys[i].spin = (n.dx >= 0 ? 1 : -1) * 9
                toys[i].jolt(400, normal: n)
                // It is told even when it only caught up with the toy
                if closing >= 0 { knocks.append((index, .zero)) }
            }
        }
        return knocks
    }

    private mutating func trailCord(of i: Int, world: CompanionWorld, medium: Medium, dt: Double) {
        let toy = toys[i]
        guard var cord = toy.cord else { return }
        toys[i].cord = nil
        let isAir = medium == .air
        let tie = toy.kind == .balloon
            ? CGPoint(x: toy.position.x - sin(toy.angle) * toy.radius * 1.35, y: toy.position.y + cos(toy.angle) * toy.radius * 1.35)
            : CGPoint(x: toy.position.x, y: toy.position.y + (isAir ? toy.radius * 0.92 : 0))
        let floor = world.floor(of: world.region(of: toy.position))
        cord.advance(from: tie, gravity: isAir ? 1100 * gravity : 0, drag: isAir ? 1.6 : 5,
                     air: world.air(at: toy.position), dt: dt) { point in
            guard isAir else { return nil }
            var y = floor
            // Only what it could be lying on: a ledge it is not already well under
            for ledge in world.ledges where ledge.spans(point.x) && ledge.y > point.y - 12 && ledge.y < y { y = ledge.y }
            return y
        }
        toys[i].cord = cord
    }

    /// Dust kicked up by a hard landing.
    private mutating func puff(_ i: Int, speed: Double, normal: CGVector) {
        guard speed > 700 else { return }
        let spot = CGPoint(x: toys[i].position.x - normal.dx * toys[i].radius, y: toys[i].position.y - normal.dy * toys[i].radius)
        for side in [-1.0, -0.4, 0.4, 1.0] {
            particles.append(CompanionParticle(
                position: spot,
                velocity: CGPoint(x: -normal.dy * side * 120 + normal.dx * 40, y: normal.dx * side * 120 + normal.dy * 40),
                duration: 0.5, size: 10, kind: .dust))
        }
    }
}

extension CompanionWorld {
    /// The floor of the screen with this frame.
    func floor(of region: CGRect) -> CGFloat {
        screens.first { $0.frame == region }?.floorY ?? region.maxY
    }

    /// How the air moves at `point`: the wind, and what a pointer rushing past drags along.
    public func air(at point: CGPoint) -> CGPoint {
        let wind = wind.velocity(at: point)
        guard let pointer, pointer.speed > 250 else { return wind }
        let near = 1 - pointer.distance(to: point) / 170
        guard near > 0 else { return wind }
        let share = near * near * (3 - 2 * near) * 0.7
        return CGPoint(x: wind.x + pointer.velocity.x * share, y: wind.y + pointer.velocity.y * share)
    }
}
