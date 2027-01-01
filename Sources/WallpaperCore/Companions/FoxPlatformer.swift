import CoreGraphics
import Foundation

/// The fox on a desk with solid windows: seen from the side, it stands on ledges under real
/// gravity, leaps between them, rides a moving window and falls when one closes.
extension FoxCompanion {
    /// How far below `position` the paws are, at scale 1.
    static let footDrop = 24.0
    /// Highest ledge and widest gap one leap covers, at scale 1.
    static let maxRise = 430.0
    static let maxLeap = 620.0

    private func foot(_ scale: Double) -> CGFloat { position.y + Self.footDrop * scale }

    /// On the floor behind a window, where nobody can see it. Window ledges are already cut to
    /// their visible parts.
    var isHidden: Bool {
        footing?.id == 0 && world.obstacles.contains { $0.contains(CGPoint(x: position.x, y: position.y - 8)) }
    }

    /// Keeps the fox on its surface, following a window that moves and dropping it when it goes.
    mutating func holdFooting(dt: Double, scale: Double) {
        guard activity != .airborne else { return }
        guard let standing = footing else {
            if let ledge = world.ledge(under: CGPoint(x: position.x, y: foot(scale)), tolerance: 6),
               ledge.y - foot(scale) <= 6 {
                footing = ledge
            } else {
                fall()
            }
            return
        }
        // Where the window that carried the fox is now
        let moved = standing.id == 0 ? nil : world.ledges.first { $0.id == standing.id }
        if let moved {
            let dx = moved.anchor.x - standing.anchor.x, dy = moved.anchor.y - standing.anchor.y
            if hypot(dx, dy) > 400 {
                // Yanked out from under the paws: too quick to bring the fox along
                drift = .zero
                fall()
                return
            }
            carry.x += dx
            carry.y += dy
        }
        // Windows are only read a few times a second, so ride the move out smoothly
        let share = 1 - exp(-dt * 25)
        let blend = 1 - exp(-dt * 12)
        drift.x += (carry.x * share / dt - drift.x) * blend
        drift.y += (carry.y * share / dt - drift.y) * blend
        position.x += carry.x * share
        carry.x -= carry.x * share
        carry.y -= carry.y * share
        let here = world.ledges.filter { $0.id == standing.id && $0.spans(position.x) }
            .min { abs($0.y - standing.y) < abs($1.y - standing.y) }
        guard let here else {
            fall()
            return
        }
        let floorStep = here.y - standing.y
        if standing.id == 0 && abs(floorStep) > 40 {
            // The next screen's floor: drop down to it, or hop up
            if floorStep > 0 { fall() } else { jump(to: CGPoint(x: position.x + facing * 40, y: here.y), scale: scale) }
            return
        }
        footing = here
        position.y = here.y - carry.y - Self.footDrop * scale
    }

    mutating func fall() {
        footing = nil
        carry = .zero
        // Coming off a moving window, it flies on the way the window was going
        let kept = CompanionHold.clamped(drift)
        velocity = CGPoint(x: velocity.x + kept.x, y: min(0, kept.y))
        drift = .zero
        enter(.airborne)
    }

    /// Leaps so the paws come down on `landing`.
    mutating func jump(to landing: CGPoint, scale: Double) {
        let gravity = Self.leapGravity * scale
        let from = foot(scale)
        let apex = min(from, landing.y) - 50 * scale
        let rise = (2 * gravity * (from - apex)).squareRoot()
        let airtime = rise / gravity + (2 * (landing.y - apex) / gravity).squareRoot()
        let dx = landing.x - position.x
        if abs(dx) > 3 { facing = dx >= 0 ? 1 : -1 }
        footing = nil
        carry = .zero
        drift = .zero
        velocity = CGPoint(x: dx / airtime, y: -rise)
        squashVelocity -= 1.4
        enter(.airborne)
    }

    /// Airborne: held by the pointer, or leaping, falling or thrown.
    mutating func fly(dt: Double, scale: Double) {
        if let hold {
            let before = velocity.x
            hold.follow(&position, &velocity, dt: dt)
            dangle(pull: (velocity.x - before) / dt, dt: dt, scale: scale)
            if abs(velocity.x) > 60 { facing = velocity.x >= 0 ? 1 : -1 }
            stridePhase += dt * 9
            return
        }
        if !world.isSolid {
            skid(dt: dt, scale: scale)
            return
        }
        velocity.y += Self.leapGravity * scale * dt
        tumble(dt: dt)
        let before = foot(scale)
        let start = position
        position.x += velocity.x * dt
        position.y += velocity.y * dt
        // Thrown, it bounces off a window's sides and underside; the top is there to land on
        if isThrown, let hit = world.collision(from: start, to: position, radius: 18 * scale), hit.normal.dy >= 0 {
            position = hit.point
            if hit.normal.dx * velocity.x < 0 { velocity.x *= -0.5 }
            if hit.normal.dy * velocity.y < 0 { velocity.y *= -0.3 }
            spin *= -0.6
            spawnBurst(at: hit.point, count: 3, kind: .star, speed: 60 * scale, size: 9 * scale)
        }
        let kept = clampToSafeArea(position)
        // Bounces off the walls when thrown hard
        if kept.x != position.x { velocity.x = abs(velocity.x) > 500 ? -velocity.x * 0.45 : 0 }
        // Thrown at the top of the screen, it stops there and drops
        if kept.y > position.y {
            position.y = kept.y
            velocity.y = max(0, velocity.y)
        }
        position.x = kept.x

        if let index = lures.firstIndex(where: {
            hypot($0.position.x - position.x, $0.position.y - position.y) <= 36 * scale
        }) {
            caught(lures.remove(at: index), scale: scale)
            caughtInAir = true
        }

        guard velocity.y > 0 else { return }
        let after = foot(scale)
        let crossed = world.ledges.filter { $0.spans(position.x) && before <= $0.y + 1 && after >= $0.y }
            .min { $0.y < $1.y }
        let region = world.region(of: position)
        let floor = world.screens.first { $0.frame == region }?.floorY ?? region.maxY
        guard crossed != nil || after >= floor else { return }
        let ground = crossed ?? CompanionLedge(id: 0, minX: region.minX, maxX: region.maxX, y: floor,
                                               anchor: region.origin)
        let impact = velocity.y
        if isThrown && impact > 620 * scale {
            // Hits hard enough to come up again, lower each time
            position.y = ground.y - Self.footDrop * scale
            velocity = CGPoint(x: velocity.x * 0.72, y: -impact * 0.36)
            spin *= 0.5
            land(impactSpeed: impact, scale: scale)
            spawnBurst(at: CGPoint(x: position.x, y: ground.y - 4), count: 4, kind: .dust,
                       speed: 55 * scale, size: 10 * scale)
            return
        }
        isThrown = false
        spin = 0
        footing = ground
        position.y = ground.y - Self.footDrop * scale
        velocity = CGPoint(x: velocity.x * 0.35, y: 0)
        land(impactSpeed: impact, scale: scale)
        let happy = caughtInAir
        caughtInAir = false
        let plays = isPlayLeap
        isPlayLeap = false
        enter(!lures.isEmpty ? .running : plays ? .playing : (happy ? .celebrating : .idle))
    }

    /// Hangs from the hand like a pendulum: it lags behind as the hand speeds up and swings on
    /// when it stops.
    private mutating func dangle(pull: Double, dt: Double, scale: Double) {
        let length = 60 * scale
        let limit = 8000 * scale
        let sideways = min(limit, max(-limit, pull))
        let swing = (sideways * cos(flipAngle) - Self.leapGravity * scale * sin(flipAngle)) / length
        spin = (spin + swing * dt) * exp(-3.2 * dt)
        flipAngle += spin * dt
        if abs(flipAngle) > 1.3 {
            flipAngle = flipAngle > 0 ? 1.3 : -1.3
            spin = 0
        }
    }

    /// Spins with the throw, then turns its paws down again on the way to the ground, as cats do.
    private mutating func tumble(dt: Double) {
        guard isThrown || flipAngle != 0 else { return }
        if velocity.y > 0 { rightItself(dt: dt) }
        flipAngle += spin * dt
    }

    private mutating func rightItself(dt: Double) {
        let upright = (flipAngle / (2 * .pi)).rounded() * 2 * .pi
        let omega = 16.0
        spin += (omega * omega * (upright - flipAngle) - 2 * omega * spin) * dt
    }

    /// Two foxes on the same ground make room for each other, and one that is thrown bowls the
    /// other over.
    static func meet(_ a: inout FoxCompanion, _ b: inout FoxCompanion, dt: Double, scale: Double) {
        let dx = a.position.x - b.position.x, dy = a.position.y - b.position.y
        let reach = 58 * scale
        guard a.hold == nil, b.hold == nil, hypot(dx, dy) < reach,
              !a.world.isFrozen(a.position), !b.world.isFrozen(b.position) else { return }
        let side: Double = dx == 0 ? 1 : (dx > 0 ? 1 : -1)
        let closing = (a.velocity.x - b.velocity.x) * side
        if a.isThrown != b.isThrown, closing < -260 {
            if a.isThrown { a.bowl(over: &b, towards: -side) } else { b.bowl(over: &a, towards: side) }
            return
        }
        let settled = [a.activity, b.activity].allSatisfy { $0 != .airborne && $0 != .pouncing }
        guard settled, abs(dy) < 30 * scale else { return }
        // A sleeper stays put and the other steps round it
        let push = side * (reach - abs(dx)) * min(1, dt * 6)
        a.sidle(by: a.activity == .sleeping ? 0 : push / 2)
        b.sidle(by: b.activity == .sleeping ? 0 : -push / 2)
    }

    private mutating func bowl(over other: inout FoxCompanion, towards side: Double) {
        let speed = min(700, abs(velocity.x) * 0.6)
        velocity.x *= -0.35
        other.footing = nil
        other.carry = .zero
        other.idleSinceClick = 0
        other.enter(.airborne)
        other.velocity = CGPoint(x: side * speed, y: world.isSolid ? -420 : 0)
        other.isThrown = true
        other.spin = side * 6
        other.spawnBurst(at: other.position, count: 4, kind: .star, speed: 80, size: 11)
    }

    private mutating func sidle(by dx: Double) {
        var x = position.x + dx
        if let footing { x = min(max(x, footing.minX + 2), max(footing.minX + 2, footing.maxX - 2)) }
        position = clampToSafeArea(CGPoint(x: x, y: position.y))
    }

    /// Thrown on a flat desk, seen from above: it slides to a stop, bouncing off the edges.
    private mutating func skid(dt: Double, scale: Double) {
        let keep = exp(-2.6 * dt)
        velocity = CGPoint(x: velocity.x * keep, y: velocity.y * keep)
        rightItself(dt: dt)
        flipAngle += spin * dt
        position.x += velocity.x * dt
        position.y += velocity.y * dt
        let kept = clampToSafeArea(position)
        if kept.x != position.x { velocity.x *= -0.5 }
        if kept.y != position.y { velocity.y *= -0.5 }
        position = kept
        // Let go while it swung, it finishes turning its paws down first
        let tilt = abs(flipAngle.remainder(dividingBy: 2 * .pi))
        if hypot(velocity.x, velocity.y) < 70, tilt < 0.05 {
            spin = 0
            land(impactSpeed: 300, scale: scale)
            isThrown = false
            enter(.idle)
        }
    }

    public func grabbable(at point: CGPoint, scale: Double) -> Int? {
        hypot(point.x - position.x, point.y - (position.y - 12 * scale)) <= 58 * scale ? 0 : nil
    }

    public mutating func release(velocity hand: CGPoint) {
        guard hold != nil else { return }
        hold = nil
        // The hand may have carried it past the edge of the desk
        position = clampToSafeArea(position)
        velocity = CompanionHold.clamped(hand)
        let force = hypot(velocity.x, velocity.y)
        isThrown = force > 250
        // Only a throw with some air under it leaves time to turn over
        spin = world.isSolid && velocity.y < -250 ? (velocity.x >= 0 ? 1 : -1) * min(16, force / 90) : spin
        idleSinceClick = 0
    }

    /// Picks it up: from here it hangs in the air until let go.
    mutating func liftOff() {
        footing = nil
        carry = .zero
        drift = .zero
        isThrown = false
        isPlayLeap = false
        spin = 0
        flipAngle = 0
        lures = []
        idleSinceClick = 0
        enter(.airborne)
    }

    /// Looks at the pointer, hops away from a rushing one and pads over to a slow one.
    mutating func noticePointer(dt: Double, scale: Double) {
        pointerCooldown = max(0, pointerCooldown - dt)
        if hold != nil {
            if activity != .airborne { liftOff() }
            return
        }
        guard let pointer = world.pointer, activity != .sleeping, activity != .waking else { return }
        let distance = pointer.distance(to: position)
        guard distance < 380 else { return }
        lookTarget = pointer.position
        if pointer.speed > 20 { idleSinceClick = min(idleSinceClick, 6) }
        let free = activity == .idle || activity == .wandering || activity == .celebrating
        guard free, pointerCooldown == 0 else { return }
        let away: Double = position.x >= pointer.position.x ? 1 : -1
        if pointer.speed > 1200 && distance < 130 * scale {
            pointerCooldown = 2.5
            if world.isSolid, let ground = footing {
                let x = min(max(position.x + away * 220, ground.minX + 30), max(ground.minX + 30, ground.maxX - 30))
                jump(to: CGPoint(x: x, y: ground.y), scale: scale)
            } else {
                velocity = CGPoint(x: away * 520, y: (position.y >= pointer.position.y ? 1 : -1) * 260)
                enter(.airborne)
            }
        } else if activity == .idle && activityTime > 0.8 && pointer.speed < 500
                    && abs(pointer.position.x - position.x) > 110 * scale {
            pointerCooldown = 1.5
            facing = -away
            var target = CGPoint(x: pointer.position.x + away * 80 * scale, y: pointer.position.y)
            if world.isSolid, let ground = footing {
                target = CGPoint(x: min(max(target.x, ground.minX + 30), max(ground.minX + 30, ground.maxX - 30)),
                                 y: position.y)
            }
            wanderTarget = clampToSafeArea(target)
            enter(.wandering)
        }
    }

    private mutating func caught(_ lure: Lure, scale: Double) {
        ripples.append(CompanionRipple(center: lure.position, duration: 0.75, maxRadius: 85 * scale, tint: .gold))
        spawnBurst(at: lure.position, count: 8, kind: .sparkle, speed: 100 * scale, size: 11 * scale)
        spawnBurst(at: lure.position, count: 4, kind: .star, speed: 70 * scale, size: 11 * scale)
    }

    /// Chases the first firefly along ledges, leaping up or down as needed.
    mutating func chaseOnLedges(dt: Double, scale: Double, energy: Double) {
        guard let lure = lures.first, let standing = footing else {
            enter(.idle)
            return
        }
        let target = lure.position
        let feet = foot(scale)
        let goal = world.ledge(under: target) ?? standing
        let dx = target.x - position.x
        let height = feet - target.y
        let sameGround = goal.id == standing.id && abs(goal.y - standing.y) < 3

        if abs(dx) <= 46 * scale && sameGround {
            if height <= 60 * scale {
                caught(lures.removeFirst(), scale: scale)
                enter(lures.isEmpty ? .celebrating : .running)
            } else if height <= Self.maxRise * scale {
                // Snatch it out of the air
                let gravity = Self.leapGravity * scale
                let rise = (2 * gravity * height).squareRoot()
                velocity = CGPoint(x: dx / (rise / gravity), y: -rise)
                footing = nil
                squashVelocity -= 1.4
                enter(.airborne)
            } else {
                // Out of reach: sit under it, then give up
                velocity = .zero
                lookTarget = target
                if lure.age > 6 {
                    lures.removeFirst()
                    enter(.idle)
                }
            }
            return
        }

        var heading = target.x
        if !sameGround {
            let landX = min(max(target.x, goal.minX + 30), max(goal.minX + 30, goal.maxX - 30))
            let rise = feet - goal.y
            if rise <= Self.maxRise * scale {
                if abs(landX - position.x) <= Self.maxLeap * scale {
                    jump(to: CGPoint(x: landX, y: goal.y), scale: scale)
                    return
                }
                heading = landX
            } else if let step = world.ledges
                .filter({ $0.y < feet - 20 && feet - $0.y <= Self.maxRise * scale })
                .min(by: { stepCost($0, target: target) < stepCost($1, target: target) }) {
                // Too high for one leap: climb by way of another ledge
                let x = min(max(target.x, step.minX + 30), max(step.minX + 30, step.maxX - 30))
                if abs(x - position.x) <= Self.maxLeap * scale {
                    jump(to: CGPoint(x: x, y: step.y), scale: scale)
                    return
                }
                heading = x
            } else if lure.age > 6 {
                lures.removeFirst()
                enter(.idle)
                return
            }
        }
        run(towards: heading, speed: 420 * energy, dt: dt, scale: scale)
        stridePhase += dt * 16.0 * energy
        jumpHeight = pow(sin(stridePhase), 2) * 10 * scale
    }

    private func stepCost(_ ledge: CompanionLedge, target: CGPoint) -> Double {
        abs((ledge.minX + ledge.maxX) / 2 - target.x) + max(0, ledge.y - target.y)
    }

    mutating func run(towards x: CGFloat, speed: Double, dt: Double, scale: Double) {
        let dx = x - position.x
        if abs(dx) > 3 { facing = dx >= 0 ? 1 : -1 }
        let wish = max(-speed, min(speed, dx * 6))
        velocity.x += (wish - velocity.x) * (1 - exp(-dt * 10.5))
        velocity.y = 0
        position.x = clampToSafeArea(CGPoint(x: position.x + velocity.x * dt, y: position.y)).x
    }

    mutating func strollOnLedge(dt: Double, scale: Double, energy: Double) {
        guard let target = wanderTarget, footing != nil else {
            enter(.idle)
            return
        }
        if !lures.isEmpty {
            enter(.alert)
            return
        }
        let distance = abs(target.x - position.x)
        if distance <= 8 {
            jumpHeight = 0
            velocity = .zero
            enter(.idle)
            return
        }
        let pace = min(1.0, max(0.25, distance / (70.0 * scale)))
        run(towards: target.x, speed: 135 * energy * pace, dt: dt, scale: scale)
        stridePhase += dt * (4.5 + 3.5 * pace)
        jumpHeight = pow(sin(stridePhase), 2) * 4 * scale * pace
        if enteredLongAgo { enter(.idle) }
    }

    /// Picks the next outing: a leap to another ledge every other time, else a stroll along this one.
    mutating func setOffOnLedges(scale: Double) {
        guard let standing = footing else { return }
        wanderCounter += 1
        let feet = foot(scale)
        let reachable = world.ledges.filter { ledge in
            let x = min(max(position.x, ledge.minX), ledge.maxX)
            return (ledge.id != standing.id || abs(ledge.y - standing.y) > 3)
                && feet - ledge.y <= Self.maxRise * scale
                && abs(x - position.x) <= Self.maxLeap * scale * 0.8
        }
        let inView = isHidden ? reachable.filter { $0.id != 0 } : reachable
        if (isHidden || wanderCounter % 2 == 1) && !inView.isEmpty {
            let ledge = inView[(wanderCounter / 2) % inView.count]
            let span = max(0, ledge.maxX - ledge.minX - 60)
            let x = ledge.minX + 30 + span * (0.5 + 0.4 * sin(Double(wanderCounter) * wanderAngleStep))
            jump(to: CGPoint(x: x, y: ledge.y), scale: scale)
            return
        }
        var reach = cos(wanderAngleOffset + Double(wanderCounter) * wanderAngleStep) * 280
        if isHidden, let cover = world.obstacles.first(where: {
            $0.contains(CGPoint(x: position.x, y: position.y - 8))
        }) {
            // Nowhere to leap: walk out past the nearer side of the window
            let region = world.region(of: position)
            let exits = [cover.minX - 70, cover.maxX + 70].filter { $0 > region.minX && $0 < region.maxX }
            if let exit = exits.min(by: { abs($0 - position.x) < abs($1 - position.x) }) {
                reach = exit - position.x
            }
        }
        let low = standing.minX + 30, high = max(low, standing.maxX - 30)
        wanderTarget = CGPoint(x: min(high, max(low, position.x + reach)), y: position.y)
        enter(.wandering)
    }
}
