import CoreGraphics
import Foundation

/// Deep-sea bioluminescent jellyfish drifter simulation (#17).
public struct JellyfishCompanion: Equatable, DesktopCompanion {
    public enum Species: String, CaseIterable, Equatable, Sendable {
        case moon     // Ice-blue translucent Moon Jelly
        case nettle   // Warm coral-amber Pacific Sea Nettle
        case crystal  // Mint-emerald bioluminescent Crystal Jelly
        case violet   // Amethyst-magenta Crown Jelly
        case golden   // Sunlit amber-gold Medusa
        case abyssal  // Deep sapphire-indigo Phantom Jelly
    }

    public enum CurrentPattern: String, CaseIterable, Equatable, Sendable {
        case risingCurrent
        case gyre
        case pendulumDrift
        case floatingBloom
    }

    public struct Plankton: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var driftAngle: Double

        public init(position: CGPoint, age: Double = 0, driftAngle: Double = 0) {
            self.position = position
            self.age = age
            self.driftAngle = driftAngle
        }
    }

    public struct Jelly: Equatable, Sendable {
        public static let tentacleCount = 6
        public static let tentacleJoints = 8

        public var species: Species
        public var position: CGPoint
        public var velocity: CGPoint
        public var heading: Double
        public var angularVelocity: Double
        public var bellContraction: Double
        public var bellRadius: Double
        public var pulsePhase: Double
        public var pulseSpeed: Double
        public var glowBoost: Double
        public var recoilTimer: Double
        public var wanderPhase: Double
        public var driftFreq: Double
        public var tentacles: [[CGPoint]]
        fileprivate var recoilHeading: Double?
        fileprivate var pattern = CurrentPattern.risingCurrent
        fileprivate var orbit = 1.0
        fileprivate var roaming = CompanionRoaming()
        fileprivate var thrown = 0.0
        /// How far the soft bell is knocked out of shape: above 0 flattened, below 0 drawn out.
        public private(set) var wobble = 0.0
        private var wobbleVelocity = 0.0

        /// A knock at `speed` points per second sets the bell wobbling.
        fileprivate mutating func jolt(_ speed: Double) { wobbleVelocity += min(7, speed / 90) }

        fileprivate mutating func settleBell(toward shape: Double, dt: Double) {
            let omega = 15.0, damping = 0.16
            wobbleVelocity += (omega * omega * (shape - wobble) - 2 * damping * omega * wobbleVelocity) * dt
            wobble += wobbleVelocity * dt
            // At its limit a bell gives no further, or knocks would pile up speed behind it
            if abs(wobble) > 0.32 {
                wobble = wobble > 0 ? 0.32 : -0.32
                wobbleVelocity = 0
            }
        }
        /// Per-joint tentacle velocities (points/s) so filaments trail, sway, and settle with inertia.
        fileprivate var tentacleVelocity: [[CGPoint]]

        public init(
            species: Species,
            position: CGPoint,
            heading: Double,
            bellRadius: Double,
            pulsePhase: Double,
            pulseSpeed: Double,
            wanderPhase: Double,
            driftFreq: Double
        ) {
            self.species = species
            self.position = position
            self.velocity = CGPoint(x: cos(heading) * 18, y: sin(heading) * 18)
            self.heading = heading
            self.angularVelocity = 0
            self.bellContraction = 0
            self.bellRadius = bellRadius
            self.pulsePhase = pulsePhase
            self.pulseSpeed = pulseSpeed
            self.glowBoost = 0
            self.recoilTimer = 0
            self.wanderPhase = wanderPhase
            self.driftFreq = driftFreq
            self.tentacles = Self.defaultTentacles(from: position, heading: heading, bellRadius: bellRadius, scale: 1)
            self.recoilHeading = nil
            self.tentacleVelocity = Array(
                repeating: Array(repeating: .zero, count: Self.tentacleJoints),
                count: Self.tentacleCount
            )
        }

        public static func tentacleSegmentLength(bellRadius: Double, scale: Double) -> Double {
            (bellRadius * 0.42) * scale
        }

        fileprivate static func defaultTentacles(from pos: CGPoint, heading: Double, bellRadius: Double, scale: Double) -> [[CGPoint]] {
            let seg = tentacleSegmentLength(bellRadius: bellRadius, scale: scale)
            let backX = -cos(heading)
            let backY = -sin(heading)
            let perpX = -sin(heading)
            let perpY = cos(heading)
            let offsets: [Double] = [-0.68, -0.34, -0.14, 0.14, 0.34, 0.68]
            return offsets.map { frac in
                let root = CGPoint(
                    x: pos.x + backX * (bellRadius * 0.22 * scale) + perpX * (bellRadius * frac * scale),
                    y: pos.y + backY * (bellRadius * 0.22 * scale) + perpY * (bellRadius * frac * scale)
                )
                return (0..<tentacleJoints).map { j in
                    CGPoint(x: root.x + backX * seg * Double(j),
                            y: root.y + backY * seg * Double(j))
                }
            }
        }
    }

    public private(set) var bounds: CGSize
    private var world: CompanionWorld
    public let currentPattern: CurrentPattern
    public let orbitDirection: Double
    public internal(set) var jellies: [Jelly]
    public private(set) var plankton: [Plankton]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    public var hold: CompanionHold?
    /// Clock and per-monitor phases of the slowly drifting ambient current.
    private var currentTime: Double = 0
    private var currentPhases: [Double] = [0, 0, 0]

    /// Gentle negative buoyancy: a resting jelly sinks a few points per second between pulses.
    static let sinkAcceleration = 7.0
    /// Peak speed (points/s) of the ambient current's cellular eddies, plus a slowly veering drift.
    static let eddySpeed = 9.0
    static let driftSpeed = 3.5

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0, variant: Int? = nil) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe
        self.world = CompanionWorld(bounds: safe)

        let slot = abs(monitorIndex)
        let patterns = CurrentPattern.allCases
        self.currentPattern = patterns[slot % patterns.count]
        self.orbitDirection = (slot % 2 == 0) ? 1.0 : -1.0

        var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0x4E11)
        let trios: [[Species]] = [
            [.moon, .violet, .crystal],
            [.nettle, .golden, .abyssal],
            [.crystal, .nettle, .moon],
        ]
        var chosenSpecies = trios[abs(variant ?? slot) % trios.count]
        if slot >= 3 && variant == nil {
            let all = Species.allCases
            let start = (slot * 2 + rng.nextInt(in: 0...(all.count - 1))) % all.count
            chosenSpecies = [
                all[start % all.count],
                all[(start + 2) % all.count],
                all[(start + 4) % all.count],
            ]
        }

        var built: [Jelly] = []
        for idx in 0..<3 {
            let x = safe.width * rng.nextDouble(in: 0.22...0.78)
            let y = safe.height * rng.nextDouble(in: 0.24...0.76)
            let heading = rng.nextDouble(in: -.pi...(.pi))
            let radius = rng.nextDouble(in: 28...40)
            let pulsePhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let pulseSpeed = rng.nextDouble(in: 1.6...2.35)
            let wanderPhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let driftFreq = rng.nextDouble(in: 0.35...0.75)
            built.append(Jelly(
                species: chosenSpecies[idx],
                position: CGPoint(x: x, y: y),
                heading: heading,
                bellRadius: radius,
                pulsePhase: pulsePhase,
                pulseSpeed: pulseSpeed,
                wanderPhase: wanderPhase,
                driftFreq: driftFreq
            ))
        }
        self.jellies = built
        self.plankton = []
        self.ripples = []
        self.particles = []
        self.currentPhases = [
            rng.nextDouble(in: 0...(2.0 * .pi)),
            rng.nextDouble(in: 0...(2.0 * .pi)),
            rng.nextDouble(in: 0...(2.0 * .pi)),
        ]
        for i in jellies.indices {
            jellies[i].pattern = currentPattern
            jellies[i].orbit = orbitDirection
            jellies[i].roaming = CompanionRoaming(number: slot * 3 + i)
        }
    }

    public var creaturePositions: [CGPoint] { jellies.map(\.position) }

    public mutating func translate(by offset: CGPoint) {
        for i in jellies.indices { move(i, by: offset) }
    }

    /// Takes in another screen's jellies, to share one desk and one body of water.
    public mutating func absorb(_ other: JellyfishCompanion) {
        jellies += other.jellies
    }

    private mutating func move(_ i: Int, by offset: CGPoint) {
        jellies[i].position.shift(by: offset)
        for t in jellies[i].tentacles.indices {
            for j in jellies[i].tentacles[t].indices { jellies[i].tentacles[t][j].shift(by: offset) }
        }
    }

    /// Divergence-free ambient current (points/s) at `point`: the curl of a drifting cellular
    /// stream function plus a uniform drift that veers slowly. Jellies, plankton, motes, and
    /// tentacles are all carried by the same water.
    func ambientCurrent(at point: CGPoint) -> CGPoint {
        let kx = 2.0 * .pi / max(200, bounds.width * 0.9)
        let ky = 2.0 * .pi / max(200, bounds.height * 1.1)
        let px = kx * point.x + currentPhases[0] + currentTime * 0.06
        let py = ky * point.y + currentPhases[1] - currentTime * 0.045
        // psi = A sin(px) sin(py), with A·ky = eddySpeed; u = dpsi/dy, v = -dpsi/dx
        let amp = Self.eddySpeed / ky
        let u = amp * ky * sin(px) * cos(py)
        let v = -amp * kx * cos(px) * sin(py)
        let veer = currentPhases[2] + sin(currentTime * 0.021) * 2.4
        return CGPoint(x: u + cos(veer) * Self.driftSpeed, y: v + sin(veer) * Self.driftSpeed)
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
        var recoiledAny = false

        for i in jellies.indices {
            let dist = hypot(point.x - jellies[i].position.x, point.y - jellies[i].position.y)
            if dist <= jellies[i].bellRadius * 1.35 * scale {
                jellies[i].recoilTimer = 1.0
                jellies[i].glowBoost = 1.0
                let away = atan2(jellies[i].position.y - point.y, jellies[i].position.x - point.x)
                jellies[i].recoilHeading = away
                let rawCycle = jellies[i].pulsePhase / (2.0 * .pi)
                let u = rawCycle - floor(rawCycle)
                if u > 0.45 {
                    jellies[i].pulsePhase = floor(rawCycle + 1.0) * 2.0 * .pi + 0.12
                }
                recoiledAny = true
            }
        }

        if recoiledAny {
            ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 115 * scale, tint: .violet, push: 420))
            for i in 0..<8 {
                let ang = Double(i) / 8.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = (i % 2 == 0) ? .glow : .bubble
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 78 * scale, y: sin(ang) * 68 * scale - 18),
                    age: 0, duration: 0.85, size: 9 * scale, kind: kind
                ))
            }
        } else {
            plankton.append(Plankton(position: point, age: 0, driftAngle: Double(plankton.count) * 1.7))
            if plankton.count > 8 { plankton.removeFirst(plankton.count - 8) }
            ripples.append(CompanionRipple(center: point, duration: 0.95, maxRadius: 86 * scale, tint: .cyan, push: 420))
            for i in 0..<4 {
                let ang = Double(i) * (.pi * 0.5) + 0.3
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 26 * scale, y: sin(ang) * 26 * scale - 12),
                    age: 0, duration: 0.75, size: 7 * scale, kind: .glow
                ))
            }
        }
        pruneLists()
    }

    public func grabbable(at point: CGPoint, scale: Double) -> Int? {
        jellies.indices.first {
            hypot(point.x - jellies[$0].position.x, point.y - jellies[$0].position.y) <= jellies[$0].bellRadius * 1.35 * scale
        }
    }

    public mutating func release(velocity: CGPoint) {
        guard let held = hold?.index, jellies.indices.contains(held) else { return }
        hold = nil
        jellies[held].velocity = CompanionHold.clamped(velocity)
        jellies[held].thrown = 1.2
        jellies[held].glowBoost = 1
        if hypot(velocity.x, velocity.y) > 400 {
            ripples.append(CompanionRipple(center: jellies[held].position, duration: 1.0, maxRadius: 160, tint: .cyan,
                                           push: 500))
        }
    }

    public func bodies(scale: Double) -> [CompanionBody] {
        jellies.indices.map {
            CompanionBody(number: $0, position: jellies[$0].position, velocity: jellies[$0].velocity,
                          radius: jellies[$0].bellRadius * scale, mass: 3)
        }
    }

    public mutating func bump(_ number: Int, by change: CGPoint, scale: Double) {
        guard jellies.indices.contains(number), hold?.index != number else { return }
        jellies[number].velocity.x += change.x
        jellies[number].velocity.y += change.y
        let force = hypot(change.x, change.y)
        guard force > 25 else { return }
        jellies[number].jolt(force * 2)
        jellies[number].glowBoost = 1
    }

    public mutating func step(dt rawDt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))
        currentTime += dt

        // Plankton ride the current with a little wobble of their own
        for i in plankton.indices {
            plankton[i].age += dt
            guard !world.isFrozen(plankton[i].position) else { continue }
            let water = ambientCurrent(at: plankton[i].position)
            plankton[i].position.x += (water.x + cos(plankton[i].driftAngle + plankton[i].age * 1.2) * 8) * dt
            plankton[i].position.y += (water.y + sin(plankton[i].driftAngle + plankton[i].age * 0.9) * 6) * dt
            let shove = ripples.shove(at: plankton[i].position, dt: dt)
            plankton[i].position.x += shove.x * 0.2
            plankton[i].position.y += shove.y * 0.2
            plankton[i].position = clampToSafeArea(plankton[i].position)
        }
        plankton.removeAll { $0.age >= 18.0 }

        let snapshot = jellies
        var jetPulses = [Double](repeating: 0, count: jellies.count)

        for i in jellies.indices {
            guard (hold?.index == i || !world.isFrozen(jellies[i].position)) else { continue }
            let region = world.region(of: jellies[i].position)
            let center = CGPoint(x: region.midX, y: region.midY)
            let minDim = min(region.width, region.height)
            jellies[i].wanderPhase += dt
            jellies[i].thrown = max(0, jellies[i].thrown - dt)
            if let hold, hold.index == i {
                var held = jellies[i]
                hold.follow(&held.position, &held.velocity, dt: dt)
                // Led by its bell, which is drawn out by the pull
                let pulled = hypot(held.velocity.x, held.velocity.y)
                if pulled > 80 {
                    let way = atan2(held.velocity.y, held.velocity.x)
                    held.heading += atan2(sin(way - held.heading), cos(way - held.heading)) * min(1, dt * 5)
                }
                held.angularVelocity = 0
                held.settleBell(toward: -min(0.22, pulled / 4000), dt: dt)
                jellies[i] = held
                jellies[i].pulsePhase += dt * jellies[i].pulseSpeed * 2
                jellies[i].glowBoost = 1
                continue
            }
            jellies[i].settleBell(toward: 0, dt: dt)
            jellies[i].glowBoost = max(0, jellies[i].glowBoost - dt * 0.85)
            if jellies[i].recoilTimer > 0 {
                jellies[i].recoilTimer = max(0, jellies[i].recoilTimer - dt)
                if jellies[i].recoilTimer == 0 {
                    jellies[i].recoilHeading = nil
                }
            }

            let pulseRate = jellies[i].pulseSpeed * energy * (jellies[i].recoilTimer > 0 ? 1.65 : 1.0)
            jellies[i].pulsePhase += dt * pulseRate

            // Asymmetric medusa contraction-and-glide waveform
            let rawCycle = jellies[i].pulsePhase / (2.0 * .pi)
            let u = rawCycle - floor(rawCycle)
            let contraction: Double
            if u < 0.28 {
                contraction = sin((u / 0.28) * (.pi * 0.5))
            } else if u < 0.76 {
                contraction = 0.5 * (1.0 + cos(((u - 0.28) / 0.48) * .pi))
            } else {
                contraction = 0.0
            }
            jellies[i].bellContraction = contraction
            let jetPulse = u < 0.34 ? pow(sin((u / 0.34) * .pi), 1.6) : 0.0
            // Passive energy recapture: the stopping vortex under the refilling bell adds a second,
            // weaker push as it relaxes
            let refillPulse = (u >= 0.34 && u < 0.76) ? sin((u - 0.34) / 0.42 * .pi) : 0.0
            jetPulses[i] = jetPulse

            var desiredHeading = jellies[i].heading
            if let recoilHeading = jellies[i].recoilHeading, jellies[i].recoilTimer > 0 {
                desiredHeading = recoilHeading
            } else if !plankton.isEmpty {
                let targetIdx = nearestPlanktonIndex(for: jellies[i].position, bias: i)
                let target = plankton[targetIdx].position
                desiredHeading = atan2(target.y - jellies[i].position.y, target.x - jellies[i].position.x)
            } else {
                switch jellies[i].pattern {
                case .risingCurrent:
                    let pos = jellies[i].position
                    let sway = sin(jellies[i].wanderPhase * jellies[i].driftFreq + Double(i) * 1.1)
                    if pos.y > region.minY + region.height * 0.42 {
                        desiredHeading = -.pi * 0.5 + sway * 0.72 + jellies[i].orbit * 0.22
                    } else {
                        desiredHeading = (jellies[i].orbit > 0 ? -0.15 : .pi + 0.15) + sway * 0.55
                    }
                case .gyre:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let tangent = radial + jellies[i].orbit * (.pi * 0.5)
                    let targetR = minDim * (0.28 + 0.06 * Double(i % 2))
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.40)))
                    let radialTarget = pull >= 0 ? radial + .pi : radial
                    desiredHeading = CompanionMath.blendAngle(tangent, radialTarget, weight: abs(pull))
                case .pendulumDrift:
                    let targetX = center.x + sin(jellies[i].wanderPhase * jellies[i].driftFreq + Double(i)) * (region.width * 0.32)
                    let targetY = center.y + cos(jellies[i].wanderPhase * 0.35 + Double(i) * 1.3) * (region.height * 0.24)
                    desiredHeading = atan2(targetY - jellies[i].position.y, targetX - jellies[i].position.x)
                case .floatingBloom:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let outAngle = atan2(dy, dx)
                    let wave = sin(jellies[i].wanderPhase * 0.36 + Double(i) * 1.1)
                    let bloomAngle = wave >= 0
                        ? outAngle + jellies[i].orbit * 0.85
                        : outAngle + .pi - jellies[i].orbit * 0.85
                    desiredHeading = bloomAngle
                }
            }

            // Now and then a jelly drifts off to another screen
            if plankton.isEmpty && jellies[i].recoilTimer == 0,
               let waypoint = jellies[i].roaming.update(dt: dt, position: jellies[i].position, world: world) {
                desiredHeading = atan2(waypoint.y - jellies[i].position.y, waypoint.x - jellies[i].position.x)
            }

            // Soft separation between jellies
            for (j, other) in snapshot.enumerated() where j != i {
                let dx = jellies[i].position.x - other.position.x
                let dy = jellies[i].position.y - other.position.y
                let d = hypot(dx, dy)
                let avoid = (jellies[i].bellRadius + other.bellRadius) * 1.55 * scale
                if d > 1 && d < avoid {
                    let away = atan2(dy, dx)
                    desiredHeading = CompanionMath.blendAngle(desiredHeading, away, weight: (avoid - d) / avoid * 0.55)
                }
            }

            // Continuous quadratic boundary steering field (no sharp edge cliff)
            let pos = jellies[i].position
            let ahead = CGPoint(x: pos.x + jellies[i].velocity.x * 1.2, y: pos.y + jellies[i].velocity.y * 1.2)
            let pressure = world.edgePressure(
                at: ahead, in: region, marginX: max(90, region.width * 0.22), marginY: max(90, region.height * 0.22),
                crossing: jellies[i].roaming.isTravelling || !plankton.isEmpty || jellies[i].recoilTimer > 0)
            let edgeFactor = min(1.0, hypot(pressure.x, pressure.y))
            if edgeFactor > 0.001 {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredHeading = CompanionMath.blendAngle(desiredHeading, inward, weight: edgeFactor * edgeFactor * 0.88)
            }

            // Keep out of windows, and get shoved aside by one dragged over them
            if let push = world.obstaclePush(at: pos, margin: 50 * scale) {
                desiredHeading = CompanionMath.blendAngle(desiredHeading, atan2(push.direction.dy, push.direction.dx),
                                                          weight: min(0.95, push.strength * 2))
                jellies[i].velocity.x += push.direction.dx * 90 * push.strength * dt
                jellies[i].velocity.y += push.direction.dy * 90 * push.strength * dt
            }

            // Damped angular inertia turning organically during bell pulses
            let angleErr = atan2(sin(desiredHeading - jellies[i].heading), cos(desiredHeading - jellies[i].heading))
            let turnAuthority = jellies[i].recoilTimer > 0 ? 1.0 : (0.35 + 0.65 * contraction)
            let torqueGain = (jellies[i].recoilTimer > 0 ? 7.5 : (!plankton.isEmpty ? 6.2 : 4.2)) * energy
            jellies[i].angularVelocity += angleErr * torqueGain * turnAuthority * dt
            jellies[i].angularVelocity *= exp(-4.2 * dt)
            let maxOmega = ((jellies[i].recoilTimer > 0 || !plankton.isEmpty) ? 1.55 : 0.85) * energy
            jellies[i].angularVelocity = min(maxOmega, max(-maxOmega, jellies[i].angularVelocity))
            jellies[i].heading += jellies[i].angularVelocity * dt

            // Jet propulsion during squeeze (plus the weaker refill push), with drag acting on the
            // jelly's motion relative to the surrounding water rather than to the screen
            let thrust = (jellies[i].recoilTimer > 0 ? 185.0 : (!plankton.isEmpty ? 120.0 : 85.0)) * energy
            let fwdX = cos(jellies[i].heading)
            let fwdY = sin(jellies[i].heading)
            let perpX = -fwdY
            let perpY = fwdX

            let push = (jetPulse * 2.4 + refillPulse * 0.55) * thrust + 10.0 * energy
            jellies[i].velocity.x += fwdX * push * dt
            jellies[i].velocity.y += fwdY * push * dt + Self.sinkAcceleration * dt

            let water = ambientCurrent(at: jellies[i].position)
            let relX = jellies[i].velocity.x - water.x
            let relY = jellies[i].velocity.y - water.y
            let vFwd = relX * fwdX + relY * fwdY
            let vLat = relX * perpX + relY * perpY
            // A thrown jelly coasts further than one that swims
            let thrown = jellies[i].thrown > 0
            let dampedFwd = vFwd * exp(-(thrown ? 0.9 : 1.65) * dt)
            let dampedLat = vLat * exp(-(thrown ? 0.9 : 4.8) * dt)
            jellies[i].velocity = CGPoint(
                x: water.x + fwdX * dampedFwd + perpX * dampedLat,
                y: water.y + fwdY * dampedFwd + perpY * dampedLat
            )

            if jellies[i].thrown == 0 {
                let shove = ripples.shove(at: jellies[i].position, dt: dt)
                jellies[i].velocity.x += shove.x
                jellies[i].velocity.y += shove.y
            }

            // The pointer drags water with it
            if let pointer = world.pointer {
                let near = 1 - pointer.distance(to: jellies[i].position) / (150 * scale)
                if near > 0 {
                    jellies[i].velocity.x += pointer.velocity.x * near * 1.6 * dt
                    jellies[i].velocity.y += pointer.velocity.y * near * 1.6 * dt
                }
            }

            let start = jellies[i].position
            jellies[i].position.x += jellies[i].velocity.x * dt
            jellies[i].position.y += jellies[i].velocity.y * dt
            if jellies[i].thrown > 0 {
                var flying = jellies[i]
                if world.bounce(&flying.position, &flying.velocity, from: start, radius: flying.bellRadius * scale,
                                restitution: 0.4) {
                    flying.glowBoost = 1
                    flying.jolt(hypot(flying.velocity.x, flying.velocity.y) * 1.5)
                    jellies[i] = flying
                    ripples.append(CompanionRipple(center: flying.position, duration: 0.8, maxRadius: 80 * scale,
                                                   tint: .cyan))
                }
            }

            // Absorb nearby plankton
            let absorbRadius = jellies[i].bellRadius * 1.15 * scale
            if let hitIdx = plankton.firstIndex(where: {
                hypot($0.position.x - jellies[i].position.x, $0.position.y - jellies[i].position.y) <= absorbRadius
            }) {
                let eaten = plankton.remove(at: hitIdx)
                jellies[i].glowBoost = 1.0
                ripples.append(CompanionRipple(center: eaten.position, duration: 0.80, maxRadius: 68 * scale, tint: .emerald))
                for p in 0..<4 {
                    let ang = Double(p) * (.pi * 0.5) + jellies[i].heading
                    particles.append(CompanionParticle(
                        position: eaten.position,
                        velocity: CGPoint(x: cos(ang) * 34 * scale, y: sin(ang) * 34 * scale - 14),
                        age: 0, duration: 0.9, size: 8 * scale, kind: p % 2 == 0 ? .glow : .sparkle
                    ))
                }
            }
        }

        resolveBellContacts(scale: scale, dt: dt)
        for i in jellies.indices {
            guard (hold?.index == i || !world.isFrozen(jellies[i].position)) else { continue }
            reboundFromWalls(i)
            updateTentacles(for: i, dt: dt, scale: scale, jetPulse: jetPulses[i], energy: energy)
        }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        // Motes relax toward the moving water; bubbles also rise
        for i in particles.indices {
            particles[i].advance(dt: dt, drag: 1.2, flow: ambientCurrent(at: particles[i].position))
            if particles[i].kind == .bubble { particles[i].velocity.y -= 26 * dt }
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    /// Bells that touch are eased apart and trade their closing speed, like soft gel bumping.
    private mutating func resolveBellContacts(scale: Double, dt: Double) {
        guard jellies.count > 1 else { return }
        for a in 0..<(jellies.count - 1) {
            for b in (a + 1)..<jellies.count where !world.isFrozen(jellies[a].position) && !world.isFrozen(jellies[b].position) {
                let dx = jellies[a].position.x - jellies[b].position.x
                let dy = jellies[a].position.y - jellies[b].position.y
                let d = hypot(dx, dy)
                let contact = (jellies[a].bellRadius + jellies[b].bellRadius) * 1.05 * scale
                guard d < contact else { continue }
                let nx = d > 0.0001 ? dx / d : cos(Double(a) * 2.4 + 0.5)
                let ny = d > 0.0001 ? dy / d : sin(Double(a) * 2.4 + 0.5)
                let push = (contact - d) * 0.5 * min(1, dt * 12)
                jellies[a].position.x += nx * push
                jellies[a].position.y += ny * push
                jellies[b].position.x -= nx * push
                jellies[b].position.y -= ny * push
                let closing = (jellies[a].velocity.x - jellies[b].velocity.x) * nx
                    + (jellies[a].velocity.y - jellies[b].velocity.y) * ny
                if closing < -40 {
                    jellies[a].jolt(-closing)
                    jellies[b].jolt(-closing)
                }
                // Struck by one that was thrown or swung, a jelly is sent drifting too
                let isBlow = jellies[a].thrown > 0 || jellies[b].thrown > 0 || hold?.index == a || hold?.index == b
                if isBlow, closing < -220 {
                    for struck in [a, b] {
                        jellies[struck].thrown = max(jellies[struck].thrown, 0.7)
                        jellies[struck].glowBoost = 1
                    }
                }
                if closing < 0 {
                    // Restitution 0.3: mostly absorbed by the soft bells
                    let impulse = -closing * (1.0 + 0.3) * 0.5
                    jellies[a].velocity.x += nx * impulse
                    jellies[a].velocity.y += ny * impulse
                    jellies[b].velocity.x -= nx * impulse
                    jellies[b].velocity.y -= ny * impulse
                }
            }
        }
    }

    /// At the outer pad a jelly bounces softly off the glass instead of sticking to it.
    private mutating func reboundFromWalls(_ i: Int) {
        let restitution = 0.4
        let p = world.confine(jellies[i].position) { _ in .init(35) }
        var v = jellies[i].velocity
        let arriving = v
        if p.x > jellies[i].position.x && v.x < 0 || p.x < jellies[i].position.x && v.x > 0 {
            v.x = -v.x * restitution
        }
        if p.y > jellies[i].position.y && v.y < 0 || p.y < jellies[i].position.y && v.y > 0 {
            v.y = -v.y * restitution
        }
        jellies[i].position = p
        jellies[i].velocity = v
        let stopped = hypot(v.x - arriving.x, v.y - arriving.y)
        // Held against the edge it leans there; that is not a knock at every step
        if stopped > 60, hold?.index != i { jellies[i].jolt(stopped) }
    }

    /// Tentacles as inextensible chains with per-joint velocity, sub-stepped at 120 Hz or finer.
    /// Each joint feels water drag (against the current plus the bell's backward jet wake), a light
    /// sink, a straightening spring along its parent segment, and a travelling lateral wave.
    private mutating func updateTentacles(for index: Int, dt: Double, scale: Double, jetPulse: Double, energy: Double) {
        let jelly = jellies[index]
        let r = jelly.bellRadius * scale
        let segLen = Jelly.tentacleSegmentLength(bellRadius: jelly.bellRadius, scale: scale)
        let fwdX = cos(jelly.heading)
        let fwdY = sin(jelly.heading)
        let backX = -fwdX
        let backY = -fwdY
        let perpX = -fwdY
        let perpY = fwdX
        let offsets: [Double] = [-0.68, -0.34, -0.14, 0.14, 0.34, 0.68]
        let rimFactor = 1.0 - 0.16 * jelly.bellContraction
        let n = Jelly.tentacleJoints

        if jellies[index].tentacles.count != Jelly.tentacleCount {
            jellies[index].tentacles = Jelly.defaultTentacles(
                from: jelly.position, heading: jelly.heading, bellRadius: jelly.bellRadius, scale: scale
            )
        }
        if jellies[index].tentacleVelocity.count != Jelly.tentacleCount {
            jellies[index].tentacleVelocity = Array(repeating: Array(repeating: .zero, count: n), count: Jelly.tentacleCount)
        }

        let drag = 5.0
        let sink = 45.0 * scale
        let wakeSpeed = 170.0 * scale * energy * jetPulse
        let maxJointSpeed = 2500.0 * scale
        let substeps = max(1, Int((dt * 120).rounded(.up)))
        let h = dt / Double(substeps)
        let dragFactor = exp(-drag * h)

        for t in 0..<Jelly.tentacleCount {
            if jellies[index].tentacles[t].count != n {
                jellies[index].tentacles[t] = Jelly.defaultTentacles(
                    from: jelly.position, heading: jelly.heading, bellRadius: jelly.bellRadius, scale: scale
                )[t]
            }
            if jellies[index].tentacleVelocity[t].count != n {
                jellies[index].tentacleVelocity[t] = Array(repeating: .zero, count: n)
            }
            let frac = offsets[t]
            let newRoot = CGPoint(
                x: jelly.position.x + backX * (r * 0.22) + perpX * (r * frac * rimFactor),
                y: jelly.position.y + backY * (r * 0.22) + perpY * (r * frac * rimFactor)
            )
            var oldRoot = jellies[index].tentacles[t][0]
            if hypot(newRoot.x - oldRoot.x, newRoot.y - oldRoot.y) > segLen * 6 {
                // Teleported (first frame, resize): carry the filament along without a whip
                let sx = newRoot.x - oldRoot.x
                let sy = newRoot.y - oldRoot.y
                for j in 0..<n {
                    jellies[index].tentacles[t][j].x += sx
                    jellies[index].tentacles[t][j].y += sy
                    jellies[index].tentacleVelocity[t][j] = .zero
                }
                oldRoot = newRoot
            }
            // Outer tentacles splay slightly away from the bell's axis
            let splayX = backX + perpX * frac * 0.18
            let splayY = backY + perpY * frac * 0.18
            let splayLen = max(0.0001, hypot(splayX, splayY))

            for s in 1...substeps {
                let u = Double(s) / Double(substeps)
                jellies[index].tentacles[t][0] = CGPoint(x: oldRoot.x + (newRoot.x - oldRoot.x) * u,
                                                         y: oldRoot.y + (newRoot.y - oldRoot.y) * u)
                for joint in 1..<n {
                    let prev = jellies[index].tentacles[t][joint - 1]
                    let old = jellies[index].tentacles[t][joint]
                    let jointFrac = Double(joint) / Double(n - 1)

                    // Straightening spring: continue the parent segment (the splayed rim normal at the root)
                    var dirX = splayX / splayLen
                    var dirY = splayY / splayLen
                    if joint >= 2 {
                        let pp = jellies[index].tentacles[t][joint - 2]
                        let pl = max(0.0001, hypot(prev.x - pp.x, prev.y - pp.y))
                        dirX = (prev.x - pp.x) / pl
                        dirY = (prev.y - pp.y) / pl
                    }
                    let omega = 7.5 * (1.0 - 0.45 * jointFrac)
                    let targetX = prev.x + dirX * segLen
                    let targetY = prev.y + dirY * segLen

                    // Water the joint sits in: ambient current plus the jet wake streaming backward
                    let water = ambientCurrent(at: old)
                    let wake = wakeSpeed * (1.0 - 0.5 * jointFrac)
                    let flowX = water.x + backX * wake
                    let flowY = water.y + backY * wake

                    let wave = sin(jelly.pulsePhase - jointFrac * 3.2 + Double(t) * 0.85) * 380.0 * scale * jointFrac
                    var v = jellies[index].tentacleVelocity[t][joint]
                    v.x += (omega * omega * (targetX - old.x) - dirY * wave) * h
                    v.y += (omega * omega * (targetY - old.y) + dirX * wave + sink) * h
                    // Exact exponential relaxation toward the local flow (frame-rate independent drag)
                    v.x = flowX + (v.x - flowX) * dragFactor
                    v.y = flowY + (v.y - flowY) * dragFactor
                    var next = CGPoint(x: old.x + v.x * h, y: old.y + v.y * h)

                    var dx = next.x - prev.x
                    var dy = next.y - prev.y
                    let d = hypot(dx, dy)
                    if d < 0.0001 {
                        dx = backX
                        dy = backY
                    } else {
                        dx /= d
                        dy /= d
                    }
                    // Prevent joint 1 from clipping into the front of the bell dome
                    if joint == 1 {
                        let fwdDot = dx * fwdX + dy * fwdY
                        if fwdDot > -0.25 {
                            dx += backX * (fwdDot + 0.45)
                            dy += backY * (fwdDot + 0.45)
                            let ld = max(0.0001, hypot(dx, dy))
                            dx /= ld
                            dy /= ld
                        }
                    }
                    next = CGPoint(x: prev.x + dx * segLen, y: prev.y + dy * segLen)

                    var nv = CGPoint(x: (next.x - old.x) / h, y: (next.y - old.y) / h)
                    let speed = hypot(nv.x, nv.y)
                    if speed > maxJointSpeed {
                        nv.x *= maxJointSpeed / speed
                        nv.y *= maxJointSpeed / speed
                    }
                    jellies[index].tentacleVelocity[t][joint] = nv
                    jellies[index].tentacles[t][joint] = next
                }
            }
        }
    }

    private func nearestPlanktonIndex(for point: CGPoint, bias: Int) -> Int {
        if plankton.count == 1 { return 0 }
        var bestIdx = 0
        var bestScore = Double.greatestFiniteMagnitude
        for (idx, item) in plankton.enumerated() {
            let d = hypot(item.position.x - point.x, item.position.y - point.y)
            let penalty = (idx % 3 == bias % 3) ? 0.85 : 1.0
            if d * penalty < bestScore {
                bestScore = d * penalty
                bestIdx = idx
            }
        }
        return bestIdx
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        world.confine(point) { screen in
            let y = min(75, screen.height * 0.15)
            return .init(x: min(70, screen.width * 0.14), top: y, bottom: y)
        }
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}
