import CoreGraphics
import Foundation

/// The fox and its toys: it chases them, bats them up with its nose and leaps for high ones.
extension FoxCompanion {
    public func bodies(scale: Double) -> [CompanionBody] {
        let isPlaying = (activity == .playing || isPlayLeap) && batPause == 0
        // Every few bats it puts its back into one, which clears a window in the way
        let force = bats % 4 == 3 ? 1500.0 : 640.0
        return [CompanionBody(number: 0, position: CGPoint(x: position.x + facing * 10 * scale,
                                                           y: position.y - jumpHeight - 2 * scale),
                              velocity: velocity, radius: 22 * scale, mass: 5, bat: isPlaying ? force : nil)]
    }

    public mutating func bump(_ number: Int, by change: CGPoint, scale: Double) {
        guard hold == nil else { return }
        if activity == .playing || isPlayLeap {
            guard batPause == 0 else { return }
            batPause = 0.5
            bats += 1
            squashVelocity += 1.2
            spawnBurst(at: CGPoint(x: position.x + facing * 26 * scale, y: position.y - 14 * scale), count: 3,
                       kind: .star, speed: 60 * scale, size: 9 * scale)
            return
        }
        let force = hypot(change.x, change.y)
        guard force > 45, activity != .airborne, activity != .pouncing else { return }
        squashVelocity += min(3, force / 60)
        // Bonked: a sleeper wakes, and anyone turns to see what it was
        if boredLeft == 0 { playCooldown = min(playCooldown, 1) }
        if activity == .sleeping {
            enter(.waking)
        } else if force > 150, world.isSolid, footing != nil {
            footing = nil
            velocity = CGPoint(x: max(-420, min(420, change.x)), y: -300)
            enter(.airborne)
            spawnBurst(at: position, count: 4, kind: .star, speed: 80 * scale, size: 11 * scale)
        }
    }

    private var toy: ToySight? {
        chosenToy.map { world.toys[$0] }
    }

    /// The nearest one, though the one it just had enough of has to be a good deal nearer.
    private var chosenToy: Int? {
        func pull(_ index: Int) -> Double {
            let toy = world.toys[index]
            let isStale = index == lastToy && activity != .playing && !toy.isTossed && !toy.isHeld
            return distance(to: toy.position) + (isStale ? 700 : 0)
        }
        return world.toys.indices.min { pull($0) < pull($1) }
    }

    /// Starts a bout of play when a toy is near and it has rested from the last one. A toy flying
    /// past is hard to resist.
    mutating func noticeToys(dt: Double, scale: Double) {
        batPause = max(0, batPause - dt)
        playCooldown = max(0, playCooldown - dt)
        boredLeft = max(0, boredLeft - dt)
        if playLeft > 0, activity != .playing {
            // A bout goes on while it leaps after the toy, but not for ever
            playLeft -= dt
            if playLeft <= 0 { tire() }
        }
        guard hold == nil, lures.isEmpty, activity == .idle || activity == .wandering, let toy else { return }
        if toy.isTossed || toy.isHeld, toy.speed > 220, distance(to: toy.position) < 520 {
            playCooldown = min(playCooldown, 0.8)
        }
        guard playCooldown == 0, !isHidden else { return }
        guard world.isSolid else {
            begin()
            return
        }
        guard let standing = footing, let ground = world.ledge(under: toy.position) else { return }
        if ground.id == standing.id, abs(ground.y - standing.y) < 3 {
            begin()
            return
        }
        // Over to the toy's window, if one leap does it
        let side: Double = toy.position.x >= position.x ? 1 : -1
        // Beside it, unless a window is there: then right onto it
        let beside = toy.position.x - side * 60 * scale
        let isCovered = world.obstacles.contains { $0.contains(CGPoint(x: beside, y: ground.y - 4)) }
        let x = min(max(isCovered ? toy.position.x : beside, ground.minX + 30), max(ground.minX + 30, ground.maxX - 30))
        let rise = position.y + Self.footDrop * scale - ground.y
        playCooldown = 1.5
        if rise <= Self.maxRise * scale, abs(x - position.x) <= Self.maxLeap * scale {
            jump(to: CGPoint(x: x, y: ground.y), scale: scale)
        }
    }

    private mutating func begin() {
        if playLeft <= 0 { playLeft = 9 }
        enter(.playing)
        lastToy = chosenToy
    }

    /// Has had enough for a while, however often the toy rolls back against it.
    private mutating func tire() {
        playLeft = 0
        wanderCounter += 1
        playCooldown = 12 + Double((wanderCounter * 7) % 9)
        boredLeft = playCooldown
    }

    private mutating func finishPlaying(_ next: Activity) {
        tire()
        idleSinceClick = min(idleSinceClick, 6)
        velocity = .zero
        enter(next)
    }

    mutating func play(dt: Double, scale: Double, energy: Double) {
        playLeft -= dt
        jumpHeight = 0
        guard lures.isEmpty else {
            enter(.running)
            return
        }
        guard let toy, playLeft > 0 else {
            finishPlaying(self.toy == nil ? .idle : .celebrating)
            return
        }
        lookTarget = toy.position
        let dx = toy.position.x - position.x, dy = toy.position.y - position.y
        if batPause > 0 {
            // Watches where it went
            velocity.x *= exp(-6 * dt)
            velocity.y *= exp(-6 * dt)
            if abs(dx) > 12 { facing = dx >= 0 ? 1 : -1 }
            position = clampToSafeArea(CGPoint(x: position.x + velocity.x * dt, y: position.y + velocity.y * dt))
            return
        }
        stridePhase += dt * 15 * energy
        guard world.isSolid else {
            let distance = max(1, hypot(dx, dy)), speed = 340 * energy
            if abs(dx) > 3 { facing = dx >= 0 ? 1 : -1 }
            let blend = 1 - exp(-dt * 8)
            velocity.x += (dx / distance * speed - velocity.x) * blend
            velocity.y += (dy / distance * speed - velocity.y) * blend
            position = clampToSafeArea(CGPoint(x: position.x + velocity.x * dt, y: position.y + velocity.y * dt))
            jumpHeight = pow(sin(stridePhase), 2) * 12 * scale
            return
        }
        guard let standing = footing, let ground = world.ledge(under: toy.position),
              ground.id == standing.id, abs(ground.y - standing.y) < 3 || standing.id == 0 else {
            // It went over the edge: after it
            playCooldown = 0.4
            enter(.idle)
            return
        }
        let height = -dy
        if abs(dx) < 60 * scale, height > 62 * scale, height < 330 * scale, activityTime > 0.7,
           toy.velocity.y > -80 || toy.isHeld {
            let gravity = Self.leapGravity * scale
            let rise = (2 * gravity * max(30, height - 20 * scale)).squareRoot()
            velocity = CGPoint(x: dx / max(0.12, rise / gravity), y: -rise)
            footing = nil
            squashVelocity -= 1.4
            isPlayLeap = true
            enter(.airborne)
            return
        }
        // Right under one that is out of reach it waits
        let isUnder = abs(dx) < 24 * scale && height > 62 * scale
        run(towards: isUnder ? position.x : toy.position.x, speed: 380 * energy, dt: dt, scale: scale)
        jumpHeight = pow(sin(stridePhase), 2) * 9 * scale * min(1, abs(velocity.x) / 200)
    }
}
