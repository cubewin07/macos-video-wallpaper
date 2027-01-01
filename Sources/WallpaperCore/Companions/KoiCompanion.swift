import CoreGraphics
import Foundation

/// Click-interactive Koi Pond school simulation in display-local top-left coordinates (#17).
public struct KoiCompanion: Equatable, DesktopCompanion {
    public enum Variant: Int, CaseIterable, Equatable, Sendable {
        case kohaku   // Pearlescent white with vermilion-red markings
        case yamabuki // Metallic sunlit gold
        case showa    // Crisp white, charcoal ink & vermilion tri-color
        case asagi    // Indigo-slate dorsal net with vermilion cheeks & flanks
        case platinum // Luminous silver-white Ogon
        case tancho   // Snow-white with a crimson head crown
        case ochiba   // Steel-blue with copper-bronze autumn markings
        case shusui   // Sky-blue dorsal stripe with vermilion flanks
        case sanke    // Ivory white with tangerine-coral & charcoal ink flecks
    }

    public enum SwimPattern: String, CaseIterable, Equatable, Sendable {
        case figureEight
        case orbiting
        case meandering
        case shoaling
    }

    public struct Pellet: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var driftAngle: Double

        public init(position: CGPoint, age: Double = 0, driftAngle: Double = 0) {
            self.position = position
            self.age = age
            self.driftAngle = driftAngle
        }
    }

    public struct Fish: Equatable, Sendable {
        public static let jointCount = 10

        public var variant: Variant
        public var position: CGPoint
        public var angle: Double
        public var speed: Double
        public var baseSpeed: Double
        public var length: Double
        public var spine: [CGPoint]
        public var swimPhase: Double
        public var splashTimer: Double
        public var wanderPhase: Double
        public var wakeTimer: Double
        public var wanderFreqA: Double
        public var wanderFreqB: Double
        public var turnBias: Double
        public var orbitRadiusScale: Double
        /// Water-relative velocity (points/s); it can slip sideways from `angle` through a turn.
        public var velocity: CGPoint
        /// Yaw rate (rad/s), carried between frames so turns build and ease out.
        public var angularVelocity: Double
        /// Tail-beat effort, `0` gliding to about `1.6` sprinting; drives wave amplitude and frequency.
        public var tailBeat: Double
        /// Path the body follows; `spine` is this plus the lateral swimming wave.
        fileprivate var centerline: [CGPoint]
        fileprivate var gaitPhase: Double
        fileprivate var gaitPeriod: Double
        fileprivate var cStartTimer: Double
        fileprivate var cStartSide: Double
        fileprivate var escapeHeading: Double?
        /// Its school's habits, kept per fish so schools from several screens can mix.
        fileprivate var pattern = SwimPattern.figureEight
        fileprivate var orbit = 1.0
        fileprivate var roaming = CompanionRoaming()
        /// Seconds left of a throw, during which it bounces off the pond walls.
        fileprivate var thrown = 0.0

        public init(variant: Variant, position: CGPoint, angle: Double, baseSpeed: Double, length: Double,
                    wanderPhase: Double, wanderFreqA: Double = 0.65, wanderFreqB: Double = 0.27,
                    turnBias: Double = 0.0, orbitRadiusScale: Double = 0.32) {
            self.variant = variant
            self.position = position
            self.angle = angle
            self.speed = baseSpeed
            self.baseSpeed = baseSpeed
            self.length = length
            self.swimPhase = wanderPhase
            self.splashTimer = 0
            self.wanderPhase = wanderPhase
            self.wakeTimer = 0
            self.wanderFreqA = wanderFreqA
            self.wanderFreqB = wanderFreqB
            self.turnBias = turnBias
            self.orbitRadiusScale = orbitRadiusScale
            self.velocity = CGPoint(x: cos(angle) * baseSpeed, y: sin(angle) * baseSpeed)
            self.angularVelocity = 0
            self.tailBeat = 0.6
            let seg = length / Double(Self.jointCount - 1)
            self.spine = (0..<Self.jointCount).map { idx in
                CGPoint(x: position.x - cos(angle) * seg * Double(idx),
                        y: position.y - sin(angle) * seg * Double(idx))
            }
            self.centerline = spine
            // Burst-and-coast cycle: 1.7-2.5 s, staggered per fish
            self.gaitPhase = (wanderPhase / (2.0 * .pi)).truncatingRemainder(dividingBy: 1)
            self.gaitPeriod = 1.7 + 0.8 * (0.5 + 0.5 * sin(wanderPhase * 3.1 + baseSpeed))
            self.cStartTimer = 0
            self.cStartSide = 1
            self.escapeHeading = nil
        }
    }

    /// Forward and lateral water drag (1/s): koi glide far but barely slip sideways.
    static let forwardDrag = 0.75
    static let lateralDrag = 6.5
    /// Share of each burst-and-coast cycle spent beating the tail while cruising.
    static let burstFraction = 0.55

    public private(set) var bounds: CGSize
    private var world: CompanionWorld
    public let swimPattern: SwimPattern
    public let orbitDirection: Double
    public private(set) var fish: [Fish]
    public private(set) var pellets: [Pellet]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    public var hold: CompanionHold?

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0, variant: Int? = nil) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe
        self.world = CompanionWorld(bounds: safe)
        if monitorIndex == 0 && seed == 0 && variant == nil {
            self.swimPattern = .figureEight
            self.orbitDirection = 1.0
            self.fish = [
                Fish(variant: .kohaku, position: CGPoint(x: safe.width * 0.32, y: safe.height * 0.42),
                     angle: 0.25, baseSpeed: 105, length: 126, wanderPhase: 0.0),
                Fish(variant: .yamabuki, position: CGPoint(x: safe.width * 0.68, y: safe.height * 0.56),
                     angle: 2.60, baseSpeed: 96, length: 112, wanderPhase: 2.1),
                Fish(variant: .showa, position: CGPoint(x: safe.width * 0.48, y: safe.height * 0.72),
                     angle: -1.10, baseSpeed: 112, length: 118, wanderPhase: 4.2),
            ]
        } else {
            var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0xC01F)
            let patterns = SwimPattern.allCases
            let slot = abs(monitorIndex)
            let chosenPattern = patterns[slot % patterns.count]
            let dir = (slot % 2 == 0) ? 1.0 : -1.0
            self.swimPattern = chosenPattern
            self.orbitDirection = dir

            let trios: [[Variant]] = [
                [.kohaku, .yamabuki, .showa],
                [.asagi, .platinum, .tancho],
                [.ochiba, .shusui, .sanke],
            ]
            var variants = trios[abs(variant ?? slot) % trios.count]
            if slot >= 3 && variant == nil {
                // Rotate and remix for 4+ displays so they stay distinct from slots 0-2
                let all = Variant.allCases
                let offset = (slot * 2 + rng.nextInt(in: 0...all.count - 1)) % all.count
                variants = [
                    all[offset % all.count],
                    all[(offset + 3) % all.count],
                    all[(offset + 6) % all.count],
                ]
            }

            let baseHeading = rng.nextDouble(in: -.pi...(.pi))
            var built: [Fish] = []
            for idx in 0..<3 {
                let x = safe.width * rng.nextDouble(in: 0.20...0.80)
                let y = safe.height * rng.nextDouble(in: 0.22...0.78)
                let angle = chosenPattern == .shoaling
                    ? baseHeading + rng.nextDouble(in: -0.35...0.35)
                    : rng.nextDouble(in: -.pi...(.pi))
                let speed = rng.nextDouble(in: 86...124)
                let len = rng.nextDouble(in: 106...134)
                let wPhase = rng.nextDouble(in: 0...(2.0 * .pi))
                let freqA = rng.nextDouble(in: 0.42...0.85)
                let freqB = rng.nextDouble(in: 0.19...0.45)
                let bias = dir * rng.nextDouble(in: 0.12...0.42)
                let orbitR = rng.nextDouble(in: 0.22...0.38)
                built.append(Fish(
                    variant: variants[idx],
                    position: CGPoint(x: x, y: y),
                    angle: angle,
                    baseSpeed: speed,
                    length: len,
                    wanderPhase: wPhase,
                    wanderFreqA: freqA,
                    wanderFreqB: freqB,
                    turnBias: bias,
                    orbitRadiusScale: orbitR
                ))
            }
            self.fish = built
        }
        self.pellets = []
        self.ripples = []
        self.particles = []
        for i in fish.indices {
            fish[i].pattern = swimPattern
            fish[i].orbit = orbitDirection
            fish[i].roaming = CompanionRoaming(number: abs(monitorIndex) * 3 + i)
        }
    }

    public var creaturePositions: [CGPoint] { fish.map(\.position) }

    public mutating func translate(by offset: CGPoint) {
        for i in fish.indices {
            fish[i].position.shift(by: offset)
            for j in fish[i].spine.indices { fish[i].spine[j].shift(by: offset) }
            for j in fish[i].centerline.indices { fish[i].centerline[j].shift(by: offset) }
        }
    }

    /// Takes in another screen's school, to share one desk.
    public mutating func absorb(_ other: KoiCompanion) {
        fish += other.fish
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        handleClick(at: point, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func step(dt: Double, settings: InteractiveWallpaper) {
        step(dt: dt, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let scale = FoxCompanion.scaleFactor(for: settings.size)
        ripples.append(CompanionRipple(center: point, duration: 0.95, maxRadius: 95 * scale, tint: .water, push: 700))

        // Check if user clicked on any koi -> startle splash & dart!
        let hitRadius = 46 * scale
        var splashedAny = false
        for i in fish.indices {
            let head = fish[i].position
            let mid = fish[i].spine.count > 3 ? fish[i].spine[3] : head
            if hypot(point.x - head.x, point.y - head.y) <= hitRadius
                || hypot(point.x - mid.x, point.y - mid.y) <= hitRadius {
                startle(i, from: point)
                splashedAny = true
            }
        }

        if splashedAny {
            ripples.append(CompanionRipple(center: point, duration: 0.85, maxRadius: 115 * scale, tint: .cyan))
            for i in 0..<8 {
                let ang = Double(i) / 8.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = i % 2 == 0 ? .droplet : .bubble
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 90 * scale, y: sin(ang) * 70 * scale - 25),
                    age: 0, duration: 0.75, size: 7 * scale, kind: kind
                ))
            }
        } else {
            // Drop 3 koi treats around click location
            for i in 0..<3 {
                let ang = Double(i) * (2.0 * .pi / 3.0) + 0.4
                let offset = CGPoint(x: point.x + cos(ang) * 16 * scale,
                                     y: point.y + sin(ang) * 16 * scale)
                pellets.append(Pellet(position: offset, age: 0, driftAngle: ang))
            }
            if pellets.count > 15 { pellets.removeFirst(pellets.count - 15) }
        }
        pruneLists()
    }

    /// C-start escape: a yaw impulse whips the body into a C, then the tail kicks it away.
    private mutating func startle(_ i: Int, from point: CGPoint) {
        fish[i].splashTimer = 0.75
        let away = atan2(fish[i].position.y - point.y, fish[i].position.x - point.x)
        var turn = atan2(sin(away - fish[i].angle), cos(away - fish[i].angle))
        if abs(turn) < 0.35 { turn = (i % 2 == 0 ? 0.85 : -0.85) }
        fish[i].escapeHeading = fish[i].angle + turn
        fish[i].cStartSide = turn >= 0 ? 1 : -1
        fish[i].cStartTimer = 0.22
        fish[i].angularVelocity = fish[i].cStartSide * min(9.0, 3.5 + abs(turn) * 3.2)
        fish[i].tailBeat = 1.6
    }

    public func grabbable(at point: CGPoint, scale: Double) -> Int? {
        fish.indices.first { i in
            let mid = fish[i].spine.count > 3 ? fish[i].spine[3] : fish[i].position
            return min(hypot(point.x - fish[i].position.x, point.y - fish[i].position.y),
                       hypot(point.x - mid.x, point.y - mid.y)) <= 46 * scale
        }
    }

    public mutating func release(velocity: CGPoint) {
        guard let held = hold?.index, fish.indices.contains(held) else { return }
        hold = nil
        let thrown = CompanionHold.clamped(velocity)
        fish[held].velocity = thrown
        fish[held].speed = hypot(thrown.x, thrown.y)
        if fish[held].speed > 60 { fish[held].angle = atan2(thrown.y, thrown.x) }
        fish[held].angularVelocity = 0
        fish[held].thrown = 1.2
        // A hard throw splashes, and the rest of the pond feels it
        if fish[held].speed > 400 {
            ripples.append(CompanionRipple(center: fish[held].position, duration: 1.0, maxRadius: 160, tint: .water,
                                           push: 800))
        }
    }

    public func bodies(scale: Double) -> [CompanionBody] {
        fish.indices.flatMap { i in
            [0, 3, 6].filter { $0 < fish[i].spine.count }.map { joint in
                CompanionBody(number: i, position: fish[i].spine[joint], velocity: fish[i].velocity,
                              radius: (joint == 3 ? 15 : 10) * scale, mass: 5)
            }
        }
    }

    public mutating func bump(_ number: Int, by change: CGPoint, scale: Double) {
        guard fish.indices.contains(number), hold?.index != number else { return }
        fish[number].velocity.x += change.x
        fish[number].velocity.y += change.y
        let force = hypot(change.x, change.y)
        if force > 60, fish[number].splashTimer == 0 {
            startle(number, from: CGPoint(x: fish[number].position.x - change.x, y: fish[number].position.y - change.y))
            ripples.append(CompanionRipple(center: fish[number].position, duration: 0.7, maxRadius: 70 * scale, tint: .water))
        }
    }

    public mutating func step(dt rawDt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = FoxCompanion.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))

        for i in pellets.indices {
            pellets[i].age += dt
            pellets[i].position.x += cos(pellets[i].driftAngle + pellets[i].age) * 4 * dt
            pellets[i].position.y += sin(pellets[i].driftAngle + pellets[i].age) * 4 * dt
        }
        pellets.removeAll { $0.age >= 16.0 }
        for i in pellets.indices {
            let shove = ripples.shove(at: pellets[i].position, dt: dt)
            pellets[i].position.x += shove.x * 0.2
            pellets[i].position.y += shove.y * 0.2
        }

        let snapshotFish = fish
        // Heading-target gain (1/s): a pattern's turn-rate wish becomes an angle `rate / gain` ahead
        let headingGain = 2.6

        let shoal = snapshotFish.filter { $0.pattern == .shoaling }
        let meanShoalAngle = atan2(shoal.reduce(0.0) { $0 + sin($1.angle) },
                                   shoal.reduce(0.0) { $0 + cos($1.angle) })

        for i in fish.indices {
            guard (hold?.index == i || !world.isFrozen(fish[i].position)) else { continue }
            let region = world.region(of: fish[i].position)
            let center = CGPoint(x: region.midX, y: region.midY)
            let minDim = min(region.width, region.height)
            fish[i].wanderPhase += dt
            fish[i].wakeTimer += dt
            fish[i].thrown = max(0, fish[i].thrown - dt)
            if let hold, hold.index == i {
                // Held: it thrashes after the hand, head first
                var held = fish[i]
                hold.follow(&held.position, &held.velocity, dt: dt)
                fish[i] = held
                fish[i].speed = hypot(fish[i].velocity.x, fish[i].velocity.y)
                if fish[i].speed > 40 {
                    let heading = atan2(fish[i].velocity.y, fish[i].velocity.x)
                    fish[i].angle += atan2(sin(heading - fish[i].angle), cos(heading - fish[i].angle)) * min(1, dt * 7)
                }
                fish[i].angularVelocity = 0
                fish[i].tailBeat += (1.6 - fish[i].tailBeat) * min(1, dt * 8)
                fish[i].swimPhase += dt * 15
                continue
            }

            var desiredAngle = fish[i].angle
            var targetSpeed = fish[i].baseSpeed * energy
            var cruising = false

            if fish[i].splashTimer > 0 {
                fish[i].splashTimer = max(0, fish[i].splashTimer - dt)
                targetSpeed = fish[i].baseSpeed * 2.8 * energy
                desiredAngle = fish[i].escapeHeading ?? fish[i].angle
                if fish[i].splashTimer == 0 { fish[i].escapeHeading = nil }
                if Int((fish[i].splashTimer * 24).rounded()) % 4 == 0 {
                    particles.append(CompanionParticle(
                        position: fish[i].position,
                        velocity: CGPoint(x: cos(fish[i].angle + .pi) * 20, y: -22),
                        age: 0, duration: 0.7, size: 6 * scale, kind: .bubble
                    ))
                }
            } else if !pellets.isEmpty {
                // Pick closest pellet (biased gently per fish index so they fan out cleanly)
                let chosen = nearestPelletIndex(for: fish[i].position, bias: i)
                let target = pellets[chosen].position
                desiredAngle = atan2(target.y - fish[i].position.y, target.x - fish[i].position.x)
                targetSpeed = fish[i].baseSpeed * 2.2 * energy
                // Brake to turn: a fish slows for a sharp turn rather than circling its food
                let offAxis = atan2(sin(desiredAngle - fish[i].angle), cos(desiredAngle - fish[i].angle))
                targetSpeed *= max(0.35, 0.5 + 0.5 * cos(offAxis))
            } else {
                cruising = true
                switch fish[i].pattern {
                case .figureEight:
                    let sway = sin(fish[i].wanderPhase * fish[i].wanderFreqA) * 0.9
                        + cos(fish[i].wanderPhase * fish[i].wanderFreqB + Double(i)) * 0.5
                        + fish[i].turnBias * 0.25
                    desiredAngle = fish[i].angle + sway * 1.4 / headingGain
                case .orbiting:
                    let dx = fish[i].position.x - center.x
                    let dy = fish[i].position.y - center.y
                    let radialAngle = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let targetRadius = fish[i].orbitRadiusScale * minDim * (0.9 + 0.14 * sin(fish[i].wanderPhase * 0.5))
                    let tangentAngle = radialAngle + fish[i].orbit * (.pi * 0.5)
                    let radialPull = min(0.55, max(-0.35, (dist - targetRadius) / max(1.0, minDim * 0.45) * 0.7))
                    let radialTarget = radialPull >= 0 ? radialAngle + .pi : radialAngle
                    desiredAngle = CompanionMath.blendAngle(tangentAngle, radialTarget, weight: abs(radialPull))
                    desiredAngle += sin(fish[i].wanderPhase * fish[i].wanderFreqA) * 0.25 / headingGain
                case .meandering:
                    let lazyArc = sin(fish[i].wanderPhase * fish[i].wanderFreqB) * 0.68
                        + cos(fish[i].wanderPhase * fish[i].wanderFreqA * 0.65 + Double(i) * 1.4) * 0.42
                        + fish[i].turnBias * 0.30
                    desiredAngle = fish[i].angle + lazyArc * 1.25 / headingGain
                    targetSpeed = fish[i].baseSpeed * (0.80 + 0.32 * sin(fish[i].wanderPhase * 0.42)) * energy
                case .shoaling:
                    let schoolCurve = sin((shoal.first ?? fish[i]).wanderPhase * 0.34) * 0.65 + fish[i].turnBias * 0.45
                    let aligned = CompanionMath.blendAngle(fish[i].angle, meanShoalAngle, weight: 0.35)
                    desiredAngle = aligned + schoolCurve * 1.2 / headingGain
                }
            }

            // Soft separation from other koi
            for (j, other) in snapshotFish.enumerated() where j != i {
                let dx = fish[i].position.x - other.position.x
                let dy = fish[i].position.y - other.position.y
                let d = hypot(dx, dy)
                let avoidDist = 90 * scale
                if d > 1 && d < avoidDist {
                    let away = atan2(dy, dx)
                    desiredAngle = CompanionMath.blendAngle(desiredAngle, away, weight: (avoidDist - d) / avoidDist * 0.55)
                }
            }

            // Koi keep company: they match their neighbours' heading and drift back to them
            if cruising && !fish[i].roaming.isTravelling {
                var heading = CGPoint.zero, middle = CGPoint.zero, neighbors = 0.0
                for (j, other) in snapshotFish.enumerated() where j != i
                    && hypot(other.position.x - fish[i].position.x, other.position.y - fish[i].position.y) < 260 * scale {
                    heading.x += cos(other.angle)
                    heading.y += sin(other.angle)
                    middle.x += other.position.x
                    middle.y += other.position.y
                    neighbors += 1
                }
                if neighbors > 0 {
                    desiredAngle = CompanionMath.blendAngle(desiredAngle, atan2(heading.y, heading.x), weight: 0.2)
                    let dx = middle.x / neighbors - fish[i].position.x, dy = middle.y / neighbors - fish[i].position.y
                    if hypot(dx, dy) > 140 * scale {
                        desiredAngle = CompanionMath.blendAngle(desiredAngle, atan2(dy, dx), weight: 0.16)
                    }
                }
            }

            // Curious by turns, it noses a floating toy along
            if cruising, sin(fish[i].wanderPhase * 0.35 + Double(i) * 2.1) > 0.35,
               let toy = world.toys.filter({ !$0.isHeld }).min(by: { near($0, fish[i]) < near($1, fish[i]) }),
               near(toy, fish[i]) < 460 * scale {
                desiredAngle = atan2(toy.position.y - fish[i].position.y, toy.position.x - fish[i].position.x)
                targetSpeed *= 1.25
            }

            // A pointer rushing past scares it; one that rests draws it over to look
            if let pointer = world.pointer, fish[i].splashTimer == 0 {
                let dx = pointer.position.x - fish[i].position.x, dy = pointer.position.y - fish[i].position.y
                let distance = hypot(dx, dy)
                if pointer.speed > 900 && distance < 170 * scale {
                    startle(i, from: pointer.position)
                } else if cruising && pointer.still > 1.2 && distance < 420 {
                    let toward = atan2(dy, dx)
                    // Up close it circles rather than bumping into it
                    desiredAngle = distance < 110 * scale ? toward + fish[i].orbit * .pi * 0.55 : toward
                    targetSpeed *= 0.85
                }
            }

            // Now and then a fish sets off for another screen
            if cruising, let waypoint = fish[i].roaming.update(dt: dt, position: fish[i].position, world: world) {
                desiredAngle = atan2(waypoint.y - fish[i].position.y, waypoint.x - fish[i].position.x)
            }

            // Smooth boundary steering back into pond
            let pos = fish[i].position
            // Felt from where it will be shortly, so the turn starts early and tightens as it nears
            let ahead = CGPoint(x: pos.x + fish[i].velocity.x * 0.7, y: pos.y + fish[i].velocity.y * 0.7)
            let pressure = world.edgePressure(
                at: ahead, in: region, marginX: min(90, region.width * 0.16), marginY: min(100, region.height * 0.18),
                crossing: fish[i].roaming.isTravelling || !pellets.isEmpty || fish[i].splashTimer > 0)
            let wall = min(1.0, hypot(pressure.x, pressure.y))
            if wall > 0 {
                let centerAngle = atan2(center.y - pos.y, center.x - pos.x)
                desiredAngle = CompanionMath.blendAngle(desiredAngle, centerAngle, weight: min(0.9, wall * 1.3))
                if cruising { targetSpeed *= 1 - 0.35 * wall }
            }

            // Keep out of windows, and dart clear of one dragged over the pond
            if let push = world.obstaclePush(at: pos, margin: 40 * scale) {
                desiredAngle = CompanionMath.blendAngle(desiredAngle, atan2(push.direction.dy, push.direction.dx),
                                                        weight: min(0.95, push.strength * 2))
                fish[i].velocity.x += push.direction.dx * 160 * push.strength * dt
                fish[i].velocity.y += push.direction.dy * 160 * push.strength * dt
            }

            if fish[i].thrown == 0 {
                let shove = ripples.shove(at: pos, dt: dt)
                fish[i].velocity.x += shove.x
                fish[i].velocity.y += shove.y
            }

            // Yaw: heading error sets a wished turn rate; the body's yaw inertia eases toward it
            let turnRate = (fish[i].splashTimer > 0 ? 5.2 : (!pellets.isEmpty ? 3.8 : 1.9)) * energy
            let angleErr = atan2(sin(desiredAngle - fish[i].angle), cos(desiredAngle - fish[i].angle))
            let wishOmega = min(turnRate, max(-turnRate, angleErr * headingGain))
            var escapeKick = 0.0
            if fish[i].cStartTimer > 0 {
                // Stage 1 of the C-start: the impulse spins the head round while the body coils
                fish[i].cStartTimer = max(0, fish[i].cStartTimer - dt)
                fish[i].angularVelocity += (wishOmega - fish[i].angularVelocity) * (1 - exp(-dt * 2.5))
                // Stage 2: uncoiling, the tail's power stroke throws the fish forward
                if fish[i].cStartTimer == 0 { escapeKick = fish[i].baseSpeed * 1.3 * energy }
            } else {
                fish[i].angularVelocity += (wishOmega - fish[i].angularVelocity) * (1 - exp(-dt * 7.0))
                // Lateral grip limit: the faster the fish, the wider its tightest turn
                let gripAccel = (fish[i].splashTimer > 0 ? 1100.0 : 460.0) * energy * scale
                let maxOmega = gripAccel / max(25.0 * scale, fish[i].speed)
                fish[i].angularVelocity = min(maxOmega, max(-maxOmega, fish[i].angularVelocity))
            }
            fish[i].angle += fish[i].angularVelocity * dt
            if abs(fish[i].angle) > 64 * .pi {
                fish[i].angle = atan2(sin(fish[i].angle), cos(fish[i].angle))
            }

            // Thrust from the tail against anisotropic drag. Cruising koi burst-and-coast;
            // chasing food or fleeing they beat continuously.
            let fwdX = cos(fish[i].angle)
            let fwdY = sin(fish[i].angle)
            let perpX = -fwdY
            let perpY = fwdX
            var vFwd = fish[i].velocity.x * fwdX + fish[i].velocity.y * fwdY
            var vLat = fish[i].velocity.x * perpX + fish[i].velocity.y * perpY

            fish[i].gaitPhase += dt / fish[i].gaitPeriod
            fish[i].gaitPhase -= floor(fish[i].gaitPhase)
            let bursting = !cruising || fish[i].gaitPhase < Self.burstFraction
            var thrust = 0.0
            if bursting {
                let feedForward = Self.forwardDrag * targetSpeed / (cruising ? Self.burstFraction : 1.0)
                let feedback = (cruising ? 1.2 : 3.0) * (targetSpeed - vFwd)
                thrust = min(feedForward * 3.0 + 300 * scale, max(0, feedForward + feedback))
            }
            if fish[i].cStartTimer > 0 { thrust *= 0.25 }
            vFwd += thrust * dt + escapeKick
            // Chasing food, a koi over its target speed flares its fins to brake (cruising glides
            // and the escape sprint are left to coast)
            var brakeDrag = 0.0
            if !cruising && fish[i].splashTimer == 0 && targetSpeed > 1 && vFwd > targetSpeed {
                brakeDrag = 2.5 * min(1.0, (vFwd - targetSpeed) / targetSpeed)
            }
            vFwd *= exp(-(Self.forwardDrag + brakeDrag) * dt)
            vLat *= exp(-Self.lateralDrag * dt)
            fish[i].velocity = CGPoint(x: fwdX * vFwd + perpX * vLat, y: fwdY * vFwd + perpY * vLat)
            fish[i].speed = hypot(fish[i].velocity.x, fish[i].velocity.y)

            // Tail-beat effort follows thrust: wide fast strokes in a burst, a lazy flick while coasting
            let effortTarget = min(1.6, max(0.12, thrust / max(1.0, Self.forwardDrag * fish[i].baseSpeed * 1.6)))
            fish[i].tailBeat += (effortTarget - fish[i].tailBeat) * (1 - exp(-dt * 6.0))
            let previousPhase = fish[i].swimPhase
            fish[i].swimPhase += dt * (3.2 + 6.0 * fish[i].tailBeat + fish[i].speed * 0.012)

            let start = fish[i].position
            fish[i].position.x += fish[i].velocity.x * dt
            fish[i].position.y += fish[i].velocity.y * dt
            if fish[i].thrown > 0 {
                var flying = fish[i]
                if world.bounce(&flying.position, &flying.velocity, from: start, radius: 14 * scale) {
                    flying.angle = atan2(flying.velocity.y, flying.velocity.x)
                    flying.speed = hypot(flying.velocity.x, flying.velocity.y)
                    fish[i] = flying
                    ripples.append(CompanionRipple(center: flying.position, duration: 0.7, maxRadius: 70 * scale,
                                                   tint: .water))
                }
            }
            // Pond walls stop motion into them rather than letting it pile up
            let walled = keptInPond(fish[i].position)
            let bounce = fish[i].thrown > 0 ? -0.5 : 0.0
            if walled.x != fish[i].position.x {
                fish[i].velocity.x *= bounce
                if bounce != 0 { fish[i].angle = .pi - fish[i].angle }
            }
            if walled.y != fish[i].position.y {
                fish[i].velocity.y *= bounce
                if bounce != 0 { fish[i].angle = -fish[i].angle }
            }
            fish[i].position = walled

            // Suction feeding: food just ahead of an approaching mouth is drawn in
            let mouth = CGPoint(x: fish[i].position.x + fwdX * 9 * scale, y: fish[i].position.y + fwdY * 9 * scale)
            let suctionRadius = 64 * scale
            for p in pellets.indices {
                let px = mouth.x - pellets[p].position.x
                let py = mouth.y - pellets[p].position.y
                let d = hypot(px, py)
                guard d > 0.5, d < suctionRadius else { continue }
                let facingFood = -(px * fwdX + py * fwdY) / d
                guard facingFood > 0.35 else { continue }
                let pull = (1.0 - d / suctionRadius) * facingFood * 9.0
                let move = min(d, d * (1 - exp(-dt * pull)))
                pellets[p].position.x += px / d * move
                pellets[p].position.y += py / d * move
            }

            // Eat nearby treats
            let eatRadius = 26 * scale
            if let eatIndex = pellets.firstIndex(where: { hypot($0.position.x - fish[i].position.x, $0.position.y - fish[i].position.y) <= eatRadius }) {
                let eaten = pellets.remove(at: eatIndex)
                ripples.append(CompanionRipple(center: eaten.position, duration: 0.70, maxRadius: 60 * scale, tint: .water))
                for p in 0..<3 {
                    let ang = Double(p) * 2.1 + fish[i].angle
                    particles.append(CompanionParticle(
                        position: eaten.position,
                        velocity: CGPoint(x: cos(ang) * 28, y: -32 - Double(p) * 8),
                        age: 0, duration: 0.85, size: 7 * scale, kind: p == 0 ? .sparkle : .bubble
                    ))
                }
            }

            // Wake: each full tail stroke with real effort sheds a ring behind the tail
            let strokes = floor(fish[i].swimPhase / (2.0 * .pi)) - floor(previousPhase / (2.0 * .pi))
            if strokes > 0 && fish[i].tailBeat > 0.45 && fish[i].wakeTimer >= 0.35, let tail = fish[i].spine.last {
                fish[i].wakeTimer = 0
                ripples.append(CompanionRipple(center: tail, duration: 0.90,
                                               maxRadius: (30 + 14 * fish[i].tailBeat) * scale, tint: .water))
            } else if fish[i].wakeTimer >= 1.6 {
                fish[i].wakeTimer = 0
                ripples.append(CompanionRipple(center: fish[i].position, duration: 0.90, maxRadius: 36 * scale, tint: .water))
            }
        }

        resolveBodyContacts(scale: scale, dt: dt)
        for i in fish.indices where (hold?.index == i || !world.isFrozen(fish[i].position)) { updateSpine(of: i, scale: scale) }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].advance(dt: dt, gravity: particles[i].kind == .droplet ? 95 : 0)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    /// Rebuilds the spine: the centerline follows the head's path, then a travelling lateral wave
    /// (and the coil of a C-start) is laid over it. Derived from state each frame, so the
    /// undulation is the same at any frame rate, and every segment keeps its exact length.
    private mutating func updateSpine(of i: Int, scale: Double) {
        let n = Fish.jointCount
        let segLen = (fish[i].length * scale) / Double(n - 1)
        if fish[i].centerline.count != n {
            fish[i].centerline = (0..<n).map { idx in
                CGPoint(x: fish[i].position.x - cos(fish[i].angle) * segLen * Double(idx),
                        y: fish[i].position.y - sin(fish[i].angle) * segLen * Double(idx))
            }
        }
        if fish[i].spine.count != n { fish[i].spine = fish[i].centerline }

        fish[i].centerline[0] = fish[i].position
        for j in 1..<n {
            let prev = fish[i].centerline[j - 1]
            var dx = fish[i].centerline[j].x - prev.x
            var dy = fish[i].centerline[j].y - prev.y
            let d = hypot(dx, dy)
            if d < 0.0001 {
                dx = -cos(fish[i].angle)
                dy = -sin(fish[i].angle)
            } else {
                dx /= d
                dy /= d
            }
            fish[i].centerline[j] = CGPoint(x: prev.x + dx * segLen, y: prev.y + dy * segLen)
        }

        // Carangiform wave: amplitude grows toward the tail, about 3-8% of body length at the tip
        let tipAmp = (0.03 + 0.032 * fish[i].tailBeat) * fish[i].length * scale
        let coil = fish[i].cStartTimer > 0 ? sin(min(1, fish[i].cStartTimer / 0.22) * .pi) : 0
        fish[i].spine[0] = fish[i].position
        for j in 1..<n {
            let frac = Double(j) / Double(n - 1)
            let c = fish[i].centerline[j]
            let ahead = fish[i].centerline[j - 1]
            let tl = max(0.0001, hypot(ahead.x - c.x, ahead.y - c.y))
            let normalX = -(ahead.y - c.y) / tl
            let normalY = (ahead.x - c.x) / tl
            let envelope = frac * (0.15 + 0.85 * frac)
            var offset = sin(fish[i].swimPhase - frac * 4.2) * tipAmp * envelope
            offset += fish[i].cStartSide * coil * frac * frac * fish[i].length * scale * 0.32
            let target = CGPoint(x: c.x + normalX * offset, y: c.y + normalY * offset)
            let prev = fish[i].spine[j - 1]
            var dx = target.x - prev.x
            var dy = target.y - prev.y
            let d = hypot(dx, dy)
            if d < 0.0001 {
                dx = -cos(fish[i].angle)
                dy = -sin(fish[i].angle)
            } else {
                dx /= d
                dy /= d
            }
            fish[i].spine[j] = CGPoint(x: prev.x + dx * segLen, y: prev.y + dy * segLen)
        }
    }

    /// Soft body contact: overlapping koi are eased apart and lose the speed driving them together.
    private mutating func resolveBodyContacts(scale: Double, dt: Double) {
        guard fish.count > 1 else { return }
        for a in 0..<(fish.count - 1) {
            for b in (a + 1)..<fish.count where !world.isFrozen(fish[a].position) && !world.isFrozen(fish[b].position) {
                for (ja, jb) in [(0, 0), (0, 4), (4, 0), (4, 4)] {
                    guard ja < fish[a].spine.count, jb < fish[b].spine.count else { continue }
                    // Heads use this frame's position; mid-bodies last frame's spine
                    let pa = ja == 0 ? fish[a].position : fish[a].spine[ja]
                    let pb = jb == 0 ? fish[b].position : fish[b].spine[jb]
                    let radius = (fish[a].length + fish[b].length) * 0.5 * 0.12 * scale * 2.0
                    let dx = pa.x - pb.x
                    let dy = pa.y - pb.y
                    let d = hypot(dx, dy)
                    guard d < radius else { continue }
                    let nx = d > 0.0001 ? dx / d : cos(Double(a) * 2.1 + 0.3)
                    let ny = d > 0.0001 ? dy / d : sin(Double(a) * 2.1 + 0.3)
                    let push = (radius - d) * 0.5 * min(1, dt * 10)
                    fish[a].position.x += nx * push
                    fish[a].position.y += ny * push
                    fish[b].position.x -= nx * push
                    fish[b].position.y -= ny * push
                    let closing = (fish[a].velocity.x - fish[b].velocity.x) * nx
                        + (fish[a].velocity.y - fish[b].velocity.y) * ny
                    // One thrown or swung into the school sends whoever it strikes darting off
                    for (striker, struck, side) in [(a, b, -1.0), (b, a, 1.0)]
                    where closing < -220 && (fish[striker].thrown > 0 || hold?.index == striker)
                        && hold?.index != struck && fish[struck].splashTimer == 0 {
                        fish[struck].splashTimer = 0.8
                        fish[struck].escapeHeading = atan2(ny * side, nx * side)
                        ripples.append(CompanionRipple(center: pb, duration: 0.7, maxRadius: 70 * scale, tint: .water))
                    }
                    if closing < 0 {
                        fish[a].velocity.x -= nx * closing * 0.5
                        fish[a].velocity.y -= ny * closing * 0.5
                        fish[b].velocity.x += nx * closing * 0.5
                        fish[b].velocity.y += ny * closing * 0.5
                    }
                }
            }
        }
        for i in fish.indices where (hold?.index == i || !world.isFrozen(fish[i].position)) {
            fish[i].position = keptInPond(fish[i].position)
        }
    }

    private func near(_ toy: ToySight, _ fish: Fish) -> Double {
        hypot(toy.position.x - fish.position.x, toy.position.y - fish.position.y)
    }

    private func keptInPond(_ point: CGPoint) -> CGPoint {
        world.confine(point) { _ in .init(20) }
    }

    private func nearestPelletIndex(for point: CGPoint, bias: Int) -> Int {
        if pellets.count == 1 { return 0 }
        var bestIndex = 0
        var bestScore = Double.greatestFiniteMagnitude
        for (idx, pellet) in pellets.enumerated() {
            let d = hypot(pellet.position.x - point.x, pellet.position.y - point.y)
            let penalty = (idx % 3 == bias % 3) ? 0.85 : 1.0
            if d * penalty < bestScore {
                bestScore = d * penalty
                bestIndex = idx
            }
        }
        return bestIndex
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}
