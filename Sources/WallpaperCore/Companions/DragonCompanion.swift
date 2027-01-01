import CoreGraphics
import Foundation

/// Sinuous celestial Eastern Dragon simulation with Spirit Pearls & starlight mist (#17).
public struct DragonCompanion: Equatable, DesktopCompanion {
    public static let segmentCount = 20

    public enum Element: String, CaseIterable, Equatable, Sendable {
        case jade    // Emerald-teal Spirit Dragon
        case azure   // Celestial sapphire-cyan Azure Dragon
        case crimson // Vermilion-gold Fire Dragon
        case lunar   // Silver-violet Moon Dragon
        case sakura  // Blossom-rose & ivory Spring Dragon
    }

    public enum SkyPattern: String, CaseIterable, Equatable, Sendable {
        case skyWeave
        case celestialOrbit
        case cloudDive
        case serpentFigureEight
    }

    public struct Pearl: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var orbitPhase: Double
        /// Drift (points/s) once the dragon's draw pulls the pearl toward its jaws.
        public var velocity: CGPoint

        public init(position: CGPoint, age: Double = 0, orbitPhase: Double = 0, velocity: CGPoint = .zero) {
            self.position = position
            self.age = age
            self.orbitPhase = orbitPhase
            self.velocity = velocity
        }
    }

    public struct TrailMote: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var duration: Double
        /// Wake drift (points/s): shed sideways off the tail, slowed by air drag, rising as it cools.
        public var velocity: CGPoint

        public init(position: CGPoint, age: Double = 0, duration: Double = 0.55, velocity: CGPoint = .zero) {
            self.position = position
            self.age = age
            self.duration = duration
            self.velocity = velocity
        }
    }

    public private(set) var bounds: CGSize
    private var world: CompanionWorld
    private var roaming = CompanionRoaming()
    public let element: Element
    public let skyPattern: SkyPattern
    public let orbitDirection: Double
    public var position: CGPoint
    public var angle: Double
    public var angularVelocity: Double
    public var speed: Double
    public var baseSpeed: Double
    public var segmentSpacing: Double
    public var wavePhase: Double
    public var wanderPhase: Double
    public var surgeTimer: Double
    public private(set) var spine: [CGPoint]
    public private(set) var pearls: [Pearl]
    public private(set) var trail: [TrailMote]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    public var hold: CompanionHold?
    private var thrown = 0.0
    private var heldVelocity = CGPoint.zero

    private var pathPhase: Double
    private var surgeDuration: Double = 1.15
    private var trailAccumulator: Double = 0
    /// Path the body follows; `spine` is this plus the travelling serpentine wave.
    private var centerline: [CGPoint] = []
    /// Side the next wake mote is shed to; alternates like a vortex street.
    private var trailSide: Double = 1

    /// Effective gravity (points/s² at scale 1): dives trade height for speed, climbs pay it back.
    static let gravity = 130.0
    /// Rate (1/s) at which thrust pulls speed back toward the cruise target.
    static let speedResponse = 2.2
    /// Reach (points at scale 1) of the dragon's draw on a pearl ahead of its jaws.
    static let pearlDrawRadius = 150.0

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0, variant: Int? = nil) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe
        self.world = CompanionWorld(bounds: safe)

        let slot = abs(monitorIndex)
        let elements = Element.allCases
        let patterns = SkyPattern.allCases
        self.element = elements[abs(variant ?? slot) % elements.count]
        self.skyPattern = patterns[slot % patterns.count]
        self.orbitDirection = (slot % 2 == 0) ? 1.0 : -1.0

        var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0xD4A9)
        let start = CGPoint(
            x: safe.width * rng.nextDouble(in: 0.25...0.75),
            y: safe.height * rng.nextDouble(in: 0.28...0.72)
        )
        let initialAngle = rng.nextDouble(in: -.pi...(.pi))
        let baseSpd = rng.nextDouble(in: 145...180)
        let spacing = rng.nextDouble(in: 12.0...13.8)

        self.position = start
        self.angle = initialAngle
        self.angularVelocity = 0
        self.speed = baseSpd
        self.baseSpeed = baseSpd
        self.segmentSpacing = spacing
        self.wavePhase = rng.nextDouble(in: 0...(2.0 * .pi))
        self.wanderPhase = rng.nextDouble(in: 0...(2.0 * .pi))
        self.surgeTimer = 0
        self.pathPhase = rng.nextDouble(in: 0...(2.0 * .pi))
        self.spine = (0..<Self.segmentCount).map { idx in
            CGPoint(
                x: start.x - cos(initialAngle) * spacing * Double(idx),
                y: start.y - sin(initialAngle) * spacing * Double(idx)
            )
        }
        self.pearls = []
        self.trail = []
        self.ripples = []
        self.particles = []
        self.centerline = spine
        self.roaming = CompanionRoaming(number: slot)
    }

    public var creaturePositions: [CGPoint] { [position] }

    public mutating func translate(by offset: CGPoint) {
        position.shift(by: offset)
        for i in spine.indices { spine[i].shift(by: offset) }
        for i in centerline.indices { centerline[i].shift(by: offset) }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        handleClick(at: point, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func step(dt: Double, settings: InteractiveWallpaper) {
        step(dt: dt, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let scale = CompanionMath.scaleFactor(for: settings.size)
        let hitRadius = 48 * scale
        let upperEnd = min(6, spine.count - 1)
        let hitBody = spine[0...upperEnd].contains {
            hypot(point.x - $0.x, point.y - $0.y) <= hitRadius
        }

        let tint = elementalRippleTint
        if hitBody {
            surgeDuration = 1.15
            surgeTimer = 1.15
            ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 120 * scale, tint: tint))
            for i in 0..<10 {
                let ang = Double(i) / 10.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = (i % 3 == 0) ? .star : (i % 3 == 1 ? .ember : .sparkle)
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 110 * scale, y: sin(ang) * 95 * scale - 20),
                    age: 0, duration: 0.85, size: 11 * scale, kind: kind
                ))
            }
        } else {
            pearls.append(Pearl(position: clampToSafeArea(point), age: 0, orbitPhase: Double(pearls.count) * 1.4))
            if pearls.count > 5 { pearls.removeFirst(pearls.count - 5) }
            ripples.append(CompanionRipple(center: point, duration: 0.95, maxRadius: 90 * scale, tint: tint))
            for i in 0..<4 {
                let ang = Double(i) * (.pi * 0.5)
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 35 * scale, y: sin(ang) * 35 * scale - 15),
                    age: 0, duration: 0.75, size: 8 * scale, kind: .sparkle
                ))
            }
        }
        pruneLists()
    }

    public func grabbable(at point: CGPoint, scale: Double) -> Int? {
        spine.prefix(7).contains { hypot(point.x - $0.x, point.y - $0.y) <= 48 * scale } ? 0 : nil
    }

    public mutating func release(velocity: CGPoint) {
        guard hold != nil else { return }
        hold = nil
        let away = CompanionHold.clamped(velocity)
        let flung = hypot(away.x, away.y)
        if flung > 60 {
            angle = atan2(away.y, away.x)
            speed = max(baseSpeed, flung)
        }
        angularVelocity = 0
        thrown = 1.0
    }

    public func bodies(scale: Double) -> [CompanionBody] {
        let velocity = CGPoint(x: cos(angle) * speed, y: sin(angle) * speed)
        // It butts what it chases with its head; the rest of it only gets in the way
        return stride(from: 0, to: spine.count, by: 2).map { (joint: Int) -> CompanionBody in
            let taper = 13.0 - 8.0 * Double(joint) / Double(spine.count)
            let radius = joint == 0 ? 20.0 : taper
            return CompanionBody(number: 0, position: spine[joint], velocity: velocity, radius: radius * scale,
                                 mass: 14, bat: joint == 0 && isPlayful ? 620 : nil)
        }
    }

    public mutating func bump(_ number: Int, by change: CGPoint, scale: Double) {
        guard hold == nil else { return }
        let across = -change.x * sin(angle) + change.y * cos(angle)
        angularVelocity += max(-1.5, min(1.5, across / 60))
        speed = max(baseSpeed * 0.45, speed + change.x * cos(angle) + change.y * sin(angle))
        guard hypot(change.x, change.y) > 40 else { return }
        ripples.append(CompanionRipple(center: position, duration: 0.6, maxRadius: 60 * scale, tint: elementalRippleTint))
    }

    /// In the mood to go after a toy, for some seconds of every half minute.
    private var isPlayful: Bool { pearls.isEmpty && surgeTimer == 0 && sin(wanderPhase * 0.2) > 0.2 }

    public mutating func step(dt rawDt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        // One in the hand is moved by it even over a paused monitor, so it can be brought back
        guard hold != nil || !world.isFrozen(position) else { return }
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))

        wanderPhase += dt
        wavePhase += dt * (4.6 + speed * 0.025)

        for i in pearls.indices { pearls[i].age += dt }
        pearls.removeAll { $0.age >= 20.0 }
        drawPearls(dt: dt, scale: scale)

        let region = world.region(of: position)
        let center = CGPoint(x: region.midX, y: region.midY)
        let minDim = min(region.width, region.height)

        var desiredAngle = angle
        var targetSpeed = baseSpeed * energy
        var torqueGain = 6.2 * energy
        var maxOmega = 1.45 * energy

        if surgeTimer > 0 {
            surgeTimer = max(0, surgeTimer - dt)
            let p = 1.0 - min(1.0, surgeTimer / max(0.1, surgeDuration))
            let surgeEnv = sin(p * .pi)
            desiredAngle = angle + sin(wanderPhase * 3.8) * 1.1 * orbitDirection
            targetSpeed = baseSpeed * (1.0 + 0.95 * surgeEnv) * energy
            torqueGain = 9.0 * energy
            maxOmega = 2.25 * energy
        } else if let eatIndex = pearls.firstIndex(where: {
            hypot($0.position.x - position.x, $0.position.y - position.y) <= 30 * scale
        }) {
            let eaten = pearls.remove(at: eatIndex)
            surgeDuration = 0.55
            surgeTimer = 0.55
            ripples.append(CompanionRipple(center: eaten.position, duration: 0.85, maxRadius: 100 * scale, tint: elementalRippleTint))
            for p in 0..<8 {
                let ang = Double(p) / 8.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = p % 2 == 0 ? .star : .ember
                particles.append(CompanionParticle(
                    position: eaten.position,
                    velocity: CGPoint(x: cos(ang) * 85 * scale, y: sin(ang) * 75 * scale - 18),
                    age: 0, duration: 0.85, size: 10 * scale, kind: kind
                ))
            }
        } else if let pearl = pearls.first {
            let dx = pearl.position.x - position.x
            let dy = pearl.position.y - position.y
            desiredAngle = atan2(dy, dx) + sin(wanderPhase * 2.5) * 0.14
            targetSpeed = baseSpeed * 1.65 * energy
            // Ease off to come about for a pearl behind rather than circling it at full tilt
            let offAxis = atan2(sin(desiredAngle - angle), cos(desiredAngle - angle))
            targetSpeed *= max(0.55, 0.6 + 0.4 * cos(offAxis))
            torqueGain = 9.5 * energy
            maxOmega = 2.15 * energy
        } else {
            let lookAheadMin = min(200.0, minDim * 0.28)
            switch skyPattern {
            case .skyWeave:
                let rx = region.width * 0.34
                let ry = region.height * 0.22
                pathPhase += dt * 0.48
                var target = CGPoint(
                    x: center.x + sin(pathPhase) * rx * orbitDirection,
                    y: center.y + sin(pathPhase * 2.0 + 0.6) * ry
                )
                for _ in 0..<8 where hypot(target.x - position.x, target.y - position.y) < lookAheadMin {
                    pathPhase += 0.10
                    target = CGPoint(
                        x: center.x + sin(pathPhase) * rx * orbitDirection,
                        y: center.y + sin(pathPhase * 2.0 + 0.6) * ry
                    )
                }
                desiredAngle = atan2(target.y - position.y, target.x - position.x)
            case .celestialOrbit:
                let dx = position.x - center.x
                let dy = position.y - center.y
                let radial = atan2(dy, dx)
                let dist = max(1.0, hypot(dx, dy))
                let precess = sin(wanderPhase * 0.08 * orbitDirection) * 0.08 * minDim
                let targetR = minDim * 0.34 + precess
                let tangent = radial + orbitDirection * (.pi * 0.5)
                let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.38)))
                let radialTarget = pull >= 0 ? radial + .pi : radial
                desiredAngle = CompanionMath.blendAngle(tangent, radialTarget, weight: abs(pull))
            case .cloudDive:
                let rx = region.width * 0.32
                let ry = region.height * 0.28
                pathPhase += dt * 0.45
                var target = CGPoint(
                    x: center.x + cos(pathPhase) * rx * orbitDirection,
                    y: center.y + sin(pathPhase * 2.0) * ry
                )
                for _ in 0..<8 where hypot(target.x - position.x, target.y - position.y) < lookAheadMin {
                    pathPhase += 0.10
                    target = CGPoint(
                        x: center.x + cos(pathPhase) * rx * orbitDirection,
                        y: center.y + sin(pathPhase * 2.0) * ry
                    )
                }
                desiredAngle = atan2(target.y - position.y, target.x - position.x)
                // Beats harder into climbs on top of the gravity exchange every pattern now has
                targetSpeed = baseSpeed * (0.95 - 0.10 * sin(angle)) * energy
            case .serpentFigureEight:
                let rx = region.width * 0.35
                let ry = region.height * 0.26
                pathPhase += dt * 0.50
                var target = CGPoint(
                    x: center.x + sin(pathPhase) * rx * orbitDirection,
                    y: center.y + sin(pathPhase * 2.0) * ry
                )
                for _ in 0..<8 where hypot(target.x - position.x, target.y - position.y) < lookAheadMin {
                    pathPhase += 0.10
                    target = CGPoint(
                        x: center.x + sin(pathPhase) * rx * orbitDirection,
                        y: center.y + sin(pathPhase * 2.0) * ry
                    )
                }
                desiredAngle = atan2(target.y - position.y, target.x - position.x)
            }
        }

        // It circles a pointer that rests
        if let pointer = world.pointer, pointer.still > 1.0, surgeTimer == 0, pearls.isEmpty {
            let dx = position.x - pointer.position.x, dy = position.y - pointer.position.y
            let distance = hypot(dx, dy)
            if distance < 600 {
                let radial = atan2(dy, dx)
                let pull = min(0.55, max(-0.35, (distance - 140 * scale) / 320))
                desiredAngle = CompanionMath.blendAngle(radial + orbitDirection * .pi * 0.5,
                                                        pull >= 0 ? radial + .pi : radial, weight: abs(pull))
                maxOmega = 2.2 * energy
            }
        }

        // A toy is a pearl of another kind: it swoops at one now and then and butts it skyward
        if isPlayful, let toy = world.toys.min(by: {
            hypot($0.position.x - position.x, $0.position.y - position.y)
                < hypot($1.position.x - position.x, $1.position.y - position.y)
        }), hypot(toy.position.x - position.x, toy.position.y - position.y) < 700 * scale {
            desiredAngle = atan2(toy.position.y - position.y, toy.position.x - position.x)
            targetSpeed = baseSpeed * 1.35 * energy
            torqueGain = 9.0 * energy
            maxOmega = 2.1 * energy
        }

        // Now and then the dragon sails off to another screen
        if surgeTimer == 0, pearls.isEmpty,
           let waypoint = roaming.update(dt: dt, position: position, world: world) {
            desiredAngle = atan2(waypoint.y - position.y, waypoint.x - position.x)
        }

        // Continuous quadratic soft boundary steering field
        let pressure = world.edgePressure(
            at: position, in: region, marginX: max(95, region.width * 0.20), marginY: max(95, region.height * 0.20),
            crossing: roaming.isTravelling || !pearls.isEmpty || surgeTimer > 0)
        let edgeFactor = min(1.0, hypot(pressure.x, pressure.y))
        if edgeFactor > 0.001 {
            let inward = atan2(center.y - position.y, center.x - position.x)
            desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: edgeFactor * edgeFactor * 0.85)
        }

        // Weave clear of windows
        if let push = world.obstaclePush(at: position, margin: 60 * scale) {
            desiredAngle = CompanionMath.blendAngle(desiredAngle, atan2(push.direction.dy, push.direction.dx),
                                                    weight: min(0.92, push.strength * 2))
        }

        // Lateral grip: yaw rate is capped by the centripetal acceleration the body can sustain,
        // so the faster the dragon flies, the wider it has to turn
        let gripAccel = (surgeTimer > 0 ? 640.0 : 400.0) * energy * scale
        maxOmega = min(maxOmega, gripAccel / max(60.0 * scale, speed))

        // Subtle head-led sinusoidal S-wave carve + damped angular inertia
        let headSlither = sin(wavePhase) * 0.28
        let targetWithSlither = desiredAngle + headSlither
        let angleErr = atan2(sin(targetWithSlither - angle), cos(targetWithSlither - angle))
        angularVelocity += angleErr * torqueGain * dt
        angularVelocity *= exp(-4.8 * dt)
        angularVelocity = min(maxOmega, max(-maxOmega, angularVelocity))
        angle += angularVelocity * dt
        if abs(angle) > 64 * .pi { angle = atan2(sin(angle), cos(angle)) }

        // Energy exchange: thrust relaxes speed toward the target while gravity speeds dives
        // (heading down the screen) and slows climbs; integrated exactly for any frame rate
        let response = Self.speedResponse
        let equilibrium = targetSpeed + Self.gravity * scale * sin(angle) / response
        speed = equilibrium + (speed - equilibrium) * exp(-response * dt)
        speed = max(baseSpeed * 0.45 * energy, speed)

        thrown = max(0, thrown - dt)
        if let hold {
            // Held by the head: the body swings and trails behind it
            hold.follow(&position, &heldVelocity, dt: dt)
            speed = max(baseSpeed * 0.5, hypot(heldVelocity.x, heldVelocity.y))
            if hypot(heldVelocity.x, heldVelocity.y) > 30 {
                let heading = atan2(heldVelocity.y, heldVelocity.x)
                angle += atan2(sin(heading - angle), cos(heading - angle)) * min(1, dt * 9)
            }
            angularVelocity = 0
        } else {
            heldVelocity = .zero
            let start = position
            position.x += cos(angle) * speed * dt
            position.y += sin(angle) * speed * dt
            var flight = CGPoint(x: cos(angle) * speed, y: sin(angle) * speed)
            if thrown > 0, world.bounce(&position, &flight, from: start, radius: 20 * scale) {
                angle = atan2(flight.y, flight.x)
                speed = max(baseSpeed * 0.45 * energy, hypot(flight.x, flight.y))
            }
            let kept = clampToOuterBounds(position)
            if thrown > 0 {
                if kept.x != position.x { angle = .pi - angle }
                if kept.y != position.y { angle = -angle }
            }
            position = kept
        }

        updateSpine(scale: scale)

        // Emit luminous starlight mist from the tail tip at ~30 Hz, shed to alternate sides
        trailAccumulator += dt
        if trailAccumulator >= 0.032, spine.count >= 2 {
            trailAccumulator = 0
            let tip = spine[spine.count - 1]
            let pre = spine[spine.count - 2]
            let tl = max(0.0001, hypot(tip.x - pre.x, tip.y - pre.y))
            let backX = (tip.x - pre.x) / tl
            let backY = (tip.y - pre.y) / tl
            let shed = 22.0 * scale * trailSide
            trailSide = -trailSide
            trail.append(TrailMote(position: tip, velocity: CGPoint(
                x: -backY * shed + backX * 12 * scale,
                y: backX * shed + backY * 12 * scale
            )))
            if trail.count > 32 { trail.removeFirst(trail.count - 32) }
        }

        let moteDrag = exp(-2.4 * dt)
        for i in trail.indices {
            trail[i].age += dt
            trail[i].position.x += trail[i].velocity.x * dt
            trail[i].position.y += trail[i].velocity.y * dt
            trail[i].velocity.x *= moteDrag
            trail[i].velocity.y = trail[i].velocity.y * moteDrag - 10 * scale * dt
        }
        trail.removeAll { $0.age >= $0.duration }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].advance(dt: dt, gravity: 32)
            particles[i].velocity.x *= exp(-1.5 * dt)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    /// A pearl ahead of the jaws within reach is drawn in, faster the closer it gets; any pearl
    /// coasts on that drift under air drag and stays inside the safe area.
    private mutating func drawPearls(dt: Double, scale: Double) {
        let fwdX = cos(angle)
        let fwdY = sin(angle)
        let mouth = CGPoint(x: position.x + fwdX * 14 * scale, y: position.y + fwdY * 14 * scale)
        let reach = Self.pearlDrawRadius * scale
        let drag = exp(-3.0 * dt)
        for i in pearls.indices {
            let dx = mouth.x - pearls[i].position.x
            let dy = mouth.y - pearls[i].position.y
            let d = hypot(dx, dy)
            if d > 1, d < reach {
                let ahead = -(dx * fwdX + dy * fwdY) / d
                if ahead > 0.1 {
                    let pull = 900.0 * scale * (1.0 - d / reach) * ahead
                    pearls[i].velocity.x += dx / d * pull * dt
                    pearls[i].velocity.y += dy / d * pull * dt
                }
            }
            pearls[i].velocity.x *= drag
            pearls[i].velocity.y *= drag
            pearls[i].position.x += pearls[i].velocity.x * dt
            pearls[i].position.y += pearls[i].velocity.y * dt
            let clamped = clampToSafeArea(pearls[i].position)
            if clamped != pearls[i].position {
                pearls[i].position = clamped
                pearls[i].velocity = .zero
            }
        }
    }

    /// The centerline follows the head's path with a per-joint bend limit; the spine lays a
    /// travelling serpentine wave over it (growing toward the tail) derived from state each
    /// frame, so the undulation is the same at any frame rate. Segments keep their exact length
    /// and no joint bends more than `maxJointBend`.
    private mutating func updateSpine(scale: Double) {
        let n = Self.segmentCount
        let segLen = segmentSpacing * scale
        if spine.count != n {
            spine = (0..<n).map { idx in
                CGPoint(x: position.x - cos(angle) * segLen * Double(idx),
                        y: position.y - sin(angle) * segLen * Double(idx))
            }
        }
        if centerline.count != n { centerline = spine }
        let maxJointBend = 0.28

        func follow(_ chain: inout [CGPoint], toward targets: [CGPoint]?) {
            chain[0] = position
            for j in 1..<n {
                let prev = chain[j - 1]
                let aim = targets?[j] ?? chain[j]
                var dx = aim.x - prev.x
                var dy = aim.y - prev.y
                let d = hypot(dx, dy)
                if d < 0.0001 {
                    dx = -cos(angle)
                    dy = -sin(angle)
                }
                let refAngle: Double
                if j == 1 {
                    refAngle = angle + .pi
                } else {
                    let prevPrev = chain[j - 2]
                    refAngle = atan2(prev.y - prevPrev.y, prev.x - prevPrev.x)
                }
                let candAngle = atan2(dy, dx)
                let rawBend = atan2(sin(candAngle - refAngle), cos(candAngle - refAngle))
                let finalAngle = refAngle + min(maxJointBend, max(-maxJointBend, rawBend))
                chain[j] = CGPoint(x: prev.x + cos(finalAngle) * segLen, y: prev.y + sin(finalAngle) * segLen)
            }
        }

        follow(&centerline, toward: nil)

        var targets = centerline
        for j in 1..<n {
            let frac = Double(j) / Double(n - 1)
            let c = centerline[j]
            let ahead = centerline[j - 1]
            let tl = max(0.0001, hypot(ahead.x - c.x, ahead.y - c.y))
            let normalX = -(ahead.y - c.y) / tl
            let normalY = (ahead.x - c.x) / tl
            let amp = (2.0 + 10.0 * frac) * min(1.0, frac * 4.0) * scale
            let offset = sin(wavePhase - frac * 5.2) * amp
            targets[j] = CGPoint(x: c.x + normalX * offset, y: c.y + normalY * offset)
        }
        follow(&spine, toward: targets)
    }

    private var elementalRippleTint: CompanionRipple.Tint {
        switch element {
        case .jade: .emerald
        case .azure: .cyan
        case .crimson: .amber
        case .lunar: .violet
        case .sakura: .rose
        }
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        world.confine(point) { screen in
            let y = min(75, screen.height * 0.14)
            return .init(x: min(75, screen.width * 0.14), top: y, bottom: y)
        }
    }

    private func clampToOuterBounds(_ point: CGPoint) -> CGPoint {
        world.confine(point) { _ in .init(40) }
    }

    private mutating func pruneLists() {
        if ripples.count > 14 { ripples.removeFirst(ripples.count - 14) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
