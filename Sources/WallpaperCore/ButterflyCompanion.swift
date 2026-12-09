import CoreGraphics
import Foundation

/// Kaleidoscopic butterfly flutter simulation with nectar blossoms & 3D wing flapping (#17).
public struct ButterflyCompanion: Equatable, Sendable {
    public enum Species: String, CaseIterable, Equatable, Sendable {
        case morpho      // Iridescent cobalt-cerulean Blue Morpho
        case monarch     // Vivid tangerine & ebony-veined Monarch
        case luna        // Pale celadon-mint Luna moth/swallowtail
        case swallowtail // Blossom pink & cream Sakura Swallowtail
        case glasswing   // Translucent pearl & rose Glasswing
        case amberwing   // Warm gold & copper Amberwing

        public enum WingShape: String, Equatable, Sendable {
            case classic
            case swallowtail
            case delicate
        }

        public var wingShape: WingShape {
            switch self {
            case .luna, .swallowtail: .swallowtail
            case .glasswing: .delicate
            case .morpho, .monarch, .amberwing: .classic
            }
        }
    }

    public enum FlightPattern: String, CaseIterable, Equatable, Sendable {
        case meadowSwoop
        case spiralDance
        case breezeDrift
        case gardenWeave
    }

    public struct Blossom: Equatable, Sendable {
        public var id: Int
        public var position: CGPoint
        public var age: Double
        public var petalCount: Int
        public var rotation: Double
        public var tintIndex: Int

        public init(id: Int, position: CGPoint, age: Double = 0, petalCount: Int = 5, rotation: Double = 0, tintIndex: Int = 0) {
            self.id = id
            self.position = position
            self.age = age
            self.petalCount = petalCount
            self.rotation = rotation
            self.tintIndex = tintIndex
        }
    }

    public struct Butterfly: Equatable, Sendable {
        public var species: Species
        public var position: CGPoint
        public var velocity: CGPoint
        public var angle: Double
        public var angularVelocity: Double
        public var bankAngle: Double
        public var altitude: Double
        public var wingOpenness: Double
        public var speed: Double
        public var baseSpeed: Double
        public var wingSpan: Double
        public var wingPhase: Double
        public var wanderPhase: Double
        public var wanderFreqA: Double
        public var wanderFreqB: Double
        public var turnBias: Double
        public var perchTimer: Double
        public var perchBlossomID: Int?
        public var scatterTimer: Double
        public var glideTimer: Double
        public var sparkleTimer: Double
        fileprivate var hoverCooldown: Double
        fileprivate var glideCooldown: Double
        fileprivate var scatterHeading: Double?

        public init(
            species: Species,
            position: CGPoint,
            angle: Double,
            baseSpeed: Double,
            wingSpan: Double,
            wingPhase: Double,
            wanderPhase: Double,
            wanderFreqA: Double,
            wanderFreqB: Double,
            turnBias: Double
        ) {
            self.species = species
            self.position = position
            self.velocity = CGPoint(x: cos(angle) * baseSpeed, y: sin(angle) * baseSpeed)
            self.angle = angle
            self.angularVelocity = 0
            self.bankAngle = 0
            self.altitude = 0.65
            self.wingOpenness = 0.78
            self.speed = baseSpeed
            self.baseSpeed = baseSpeed
            self.wingSpan = wingSpan
            self.wingPhase = wingPhase
            self.wanderPhase = wanderPhase
            self.wanderFreqA = wanderFreqA
            self.wanderFreqB = wanderFreqB
            self.turnBias = turnBias
            self.perchTimer = 0
            self.perchBlossomID = nil
            self.scatterTimer = 0
            self.glideTimer = 0
            self.sparkleTimer = 0
            self.hoverCooldown = 4.0 + Double(abs(Int(wingPhase * 10)) % 5)
            self.glideCooldown = 1.8 + Double(abs(Int(wanderPhase * 10)) % 27) * 0.1
            self.scatterHeading = nil
        }
    }

    public private(set) var bounds: CGSize
    public let flightPattern: FlightPattern
    public let orbitDirection: Double
    public private(set) var butterflies: [Butterfly]
    public private(set) var blossoms: [Blossom]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    private var nextBlossomID: Int = 1

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe

        let slot = abs(monitorIndex)
        let patterns = FlightPattern.allCases
        self.flightPattern = patterns[slot % patterns.count]
        self.orbitDirection = (slot % 2 == 0) ? 1.0 : -1.0

        var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0xB077)
        let quartets: [[Species]] = [
            [.morpho, .monarch, .amberwing, .morpho],
            [.luna, .swallowtail, .glasswing, .luna],
            [.swallowtail, .amberwing, .morpho, .glasswing],
        ]
        var chosenSpecies = quartets[slot % quartets.count]
        if slot >= 3 {
            let all = Species.allCases
            let start = (slot + rng.nextInt(in: 0...(all.count - 1))) % all.count
            chosenSpecies = [
                all[start % all.count],
                all[(start + 1) % all.count],
                all[(start + 3) % all.count],
                all[(start + 4) % all.count],
            ]
        }

        var built: [Butterfly] = []
        for idx in 0..<4 {
            let x = safe.width * rng.nextDouble(in: 0.18...0.82)
            let y = safe.height * rng.nextDouble(in: 0.20...0.80)
            let angle = rng.nextDouble(in: -.pi...(.pi))
            let baseSpeed = rng.nextDouble(in: 95...135)
            let wingSpan = rng.nextDouble(in: 26...36)
            let wingPhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let wanderPhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let freqA = rng.nextDouble(in: 0.85...1.65)
            let freqB = rng.nextDouble(in: 0.35...0.78)
            let bias = orbitDirection * rng.nextDouble(in: 0.20...0.58)
            built.append(Butterfly(
                species: chosenSpecies[idx],
                position: CGPoint(x: x, y: y),
                angle: angle,
                baseSpeed: baseSpeed,
                wingSpan: wingSpan,
                wingPhase: wingPhase,
                wanderPhase: wanderPhase,
                wanderFreqA: freqA,
                wanderFreqB: freqB,
                turnBias: bias
            ))
        }
        self.butterflies = built
        self.blossoms = []
        self.ripples = []
        self.particles = []
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        for i in butterflies.indices {
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
        }
        for i in blossoms.indices {
            blossoms[i].position = clampToSafeArea(blossoms[i].position)
        }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        let scale = CompanionMath.scaleFactor(for: settings.size)
        let hitRadius = 44 * scale
        var scatteredAny = false

        for i in butterflies.indices {
            let dist = hypot(point.x - butterflies[i].position.x, point.y - butterflies[i].position.y)
            if dist <= hitRadius {
                butterflies[i].scatterTimer = 0.90
                butterflies[i].glideTimer = 0
                butterflies[i].perchTimer = 0
                butterflies[i].perchBlossomID = nil
                let away = atan2(butterflies[i].position.y - point.y, butterflies[i].position.x - point.x)
                butterflies[i].scatterHeading = away + (i % 2 == 0 ? 0.45 : -0.45)
                butterflies[i].angularVelocity += (i % 2 == 0 ? 2.4 : -2.4)
                scatteredAny = true
            }
        }

        if scatteredAny {
            ripples.append(CompanionRipple(center: point, duration: 0.85, maxRadius: 96 * scale, tint: .rose))
            for i in 0..<8 {
                let ang = Double(i) / 8.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = (i % 2 == 0) ? .sparkle : .petal
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 85 * scale, y: sin(ang) * 75 * scale - 22),
                    age: 0, duration: 0.85, size: 9 * scale, kind: kind
                ))
            }
        } else {
            let blossomID = nextBlossomID
            nextBlossomID += 1
            let blossom = Blossom(
                id: blossomID,
                position: point,
                age: 0,
                petalCount: 5 + (blossomID % 2),
                rotation: Double(blossomID) * 0.72,
                tintIndex: blossomID % 4
            )
            blossoms.append(blossom)
            if blossoms.count > 6 {
                let removedID = blossoms.removeFirst().id
                for idx in butterflies.indices where butterflies[idx].perchBlossomID == removedID {
                    butterflies[idx].perchBlossomID = nil
                    butterflies[idx].perchTimer = 0
                }
            }
            ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 84 * scale, tint: .gold))
            for i in 0..<5 {
                let ang = Double(i) / 5.0 * 2.0 * .pi + 0.2
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 38 * scale, y: sin(ang) * 32 * scale - 16),
                    age: 0, duration: 0.95, size: 8 * scale, kind: .petal
                ))
            }
        }
        pruneLists()
    }

    public mutating func step(dt rawDt: Double, settings: InteractiveWallpaper) {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))

        for i in blossoms.indices { blossoms[i].age += dt }
        let expiredIDs = Set(blossoms.filter { $0.age >= 16.0 }.map(\.id))
        if !expiredIDs.isEmpty {
            blossoms.removeAll { expiredIDs.contains($0.id) }
            for i in butterflies.indices {
                if let bid = butterflies[i].perchBlossomID, expiredIDs.contains(bid) {
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].perchTimer = 0
                }
            }
        }

        let snapshot = butterflies
        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        let marginX = max(85.0, bounds.width * 0.18)
        let marginY = max(85.0, bounds.height * 0.18)
        let minDim = min(bounds.width, bounds.height)

        for i in butterflies.indices {
            butterflies[i].wanderPhase += dt
            butterflies[i].sparkleTimer += dt

            if butterflies[i].perchTimer > 0 {
                butterflies[i].perchTimer = max(0, butterflies[i].perchTimer - dt)
                butterflies[i].speed *= exp(-8.0 * dt)
                butterflies[i].velocity.x *= exp(-8.0 * dt)
                butterflies[i].velocity.y *= exp(-8.0 * dt)
                butterflies[i].angularVelocity *= exp(-8.0 * dt)
                butterflies[i].bankAngle += (0.0 - butterflies[i].bankAngle) * min(1, dt * 8)
                butterflies[i].altitude += (0.0 - butterflies[i].altitude) * min(1, dt * 8)
                butterflies[i].wingPhase += dt * 2.8
                let targetOpen = 0.48 + 0.44 * (0.5 + 0.5 * sin(butterflies[i].wingPhase))
                butterflies[i].wingOpenness += (targetOpen - butterflies[i].wingOpenness) * min(1, dt * 8)

                if let bid = butterflies[i].perchBlossomID,
                   let blossom = blossoms.first(where: { $0.id == bid }) {
                    let target = CGPoint(x: blossom.position.x, y: blossom.position.y - 3 * scale)
                    butterflies[i].position.x += (target.x - butterflies[i].position.x) * min(1, dt * 8)
                    butterflies[i].position.y += (target.y - butterflies[i].position.y) * min(1, dt * 8)
                }
                if butterflies[i].perchTimer == 0 {
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].hoverCooldown = 6.0
                    butterflies[i].glideCooldown = 2.6
                }
                continue
            }

            var desiredAngle = butterflies[i].angle
            var targetSpeed = butterflies[i].baseSpeed * energy
            var torqueGain = 14.0 * energy
            var maxOmega = 3.2 * energy
            var approachingBlossom = false

            if butterflies[i].scatterTimer > 0 {
                butterflies[i].scatterTimer = max(0, butterflies[i].scatterTimer - dt)
                if butterflies[i].scatterTimer == 0 {
                    butterflies[i].scatterHeading = nil
                }
                let spiralTurn = orbitDirection * (1.8 + Double(i % 2) * 0.7) * dt
                if let sh = butterflies[i].scatterHeading {
                    let nextSh = sh + spiralTurn
                    butterflies[i].scatterHeading = nextSh
                    desiredAngle = nextSh
                } else {
                    desiredAngle = butterflies[i].angle + spiralTurn
                }
                targetSpeed = butterflies[i].baseSpeed * 2.15 * energy
                torqueGain = 22.0 * energy
                maxOmega = 4.6 * energy
                butterflies[i].altitude += (0.92 - butterflies[i].altitude) * min(1, dt * 4)

                if butterflies[i].sparkleTimer >= 0.09 {
                    butterflies[i].sparkleTimer = 0
                    particles.append(CompanionParticle(
                        position: butterflies[i].position,
                        velocity: CGPoint(x: -cos(butterflies[i].angle) * 22, y: -10),
                        age: 0, duration: 0.65, size: 7 * scale, kind: .sparkle
                    ))
                }
            } else if !blossoms.isEmpty {
                let targetIdx = nearestBlossomIndex(for: butterflies[i].position, bias: i)
                let blossom = blossoms[targetIdx]
                let target = CGPoint(x: blossom.position.x, y: blossom.position.y - 3 * scale)
                let dx = target.x - butterflies[i].position.x
                let dy = target.y - butterflies[i].position.y
                let dist = hypot(dx, dy)
                if dist <= 16 * scale {
                    butterflies[i].perchTimer = 2.4
                    butterflies[i].perchBlossomID = blossom.id
                    butterflies[i].glideTimer = 0
                    for p in 0..<2 {
                        let ang = Double(p) * .pi + butterflies[i].angle
                        particles.append(CompanionParticle(
                            position: blossom.position,
                            velocity: CGPoint(x: cos(ang) * 24 * scale, y: -20),
                            age: 0, duration: 0.75, size: 7 * scale, kind: p == 0 ? .petal : .sparkle
                        ))
                    }
                    continue
                }
                approachingBlossom = dist <= 85 * scale
                desiredAngle = atan2(dy, dx) + (approachingBlossom ? 0.0 : sin(butterflies[i].wanderPhase * 2.8) * 0.22)
                if approachingBlossom {
                    let decel = min(1.0, max(0.28, dist / (65.0 * scale)))
                    targetSpeed = butterflies[i].baseSpeed * 1.25 * decel * energy
                    butterflies[i].glideTimer = 0
                    butterflies[i].altitude += (0.08 - butterflies[i].altitude) * min(1, dt * 4.5)
                    torqueGain = 20.0 * energy
                    maxOmega = 4.2 * energy
                } else {
                    targetSpeed = butterflies[i].baseSpeed * 1.40 * energy
                }
            } else {
                switch flightPattern {
                case .meadowSwoop:
                    let flutter = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA) * 1.4
                        + cos(butterflies[i].wanderPhase * butterflies[i].wanderFreqB + Double(i)) * 0.85
                    desiredAngle = butterflies[i].angle + flutter * 0.65
                case .spiralDance:
                    let dx = butterflies[i].position.x - center.x
                    let dy = butterflies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let targetR = minDim * (0.24 + 0.08 * sin(butterflies[i].wanderPhase * 0.7 + Double(i)))
                    let tangent = radial + orbitDirection * (.pi * 0.5)
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.35)))
                    desiredAngle = CompanionMath.blendAngle(tangent, radial + .pi, weight: pull)
                        + sin(butterflies[i].wanderPhase * 2.0) * 0.25
                case .breezeDrift:
                    // Slowly rotating thermal breeze so butterflies sweep smoothly across the whole display
                    let breezeHeading = sin(butterflies[i].wanderPhase * 0.18) * .pi * 0.85 * orbitDirection
                    let wave = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA + Double(i)) * 0.85
                    desiredAngle = breezeHeading + wave * 0.65
                    targetSpeed = butterflies[i].baseSpeed * (0.85 + 0.30 * sin(butterflies[i].wanderPhase * 0.55)) * energy
                case .gardenWeave:
                    butterflies[i].hoverCooldown -= dt
                    if butterflies[i].hoverCooldown <= 0 {
                        butterflies[i].perchTimer = 1.2
                        butterflies[i].perchBlossomID = nil
                        butterflies[i].glideTimer = 0
                        butterflies[i].hoverCooldown = 6.5
                        continue
                    }
                    let weave = sin(butterflies[i].wanderPhase * 1.15 + Double(i)) * 1.15 + butterflies[i].turnBias * 0.45
                    desiredAngle = butterflies[i].angle + weave * 0.65
                }
            }

            // Soft separation from sibling butterflies
            if !approachingBlossom {
                for (j, other) in snapshot.enumerated() where j != i {
                    let dx = butterflies[i].position.x - other.position.x
                    let dy = butterflies[i].position.y - other.position.y
                    let d = hypot(dx, dy)
                    let avoid = 64 * scale
                    if d > 1 && d < avoid {
                        let away = atan2(dy, dx)
                        desiredAngle = CompanionMath.blendAngle(desiredAngle, away, weight: (avoid - d) / avoid * 0.50)
                    }
                }
            }

            // Continuous quadratic soft boundary steering field
            let pos = butterflies[i].position
            let leftF = max(0, (marginX - pos.x) / marginX)
            let rightF = max(0, (pos.x - (bounds.width - marginX)) / marginX)
            let topF = max(0, (marginY - pos.y) / marginY)
            let bottomF = max(0, (pos.y - (bounds.height - marginY)) / marginY)
            let edgeFactor = min(1.0, hypot(max(leftF, rightF), max(topF, bottomF)))
            if edgeFactor > 0.001 && !approachingBlossom {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: edgeFactor * edgeFactor * 0.85)
            }

            // Damped angular velocity & smooth 3D bankAngle
            let angleErr = atan2(sin(desiredAngle - butterflies[i].angle), cos(desiredAngle - butterflies[i].angle))
            butterflies[i].angularVelocity += angleErr * torqueGain * dt
            butterflies[i].angularVelocity *= exp(-6.0 * dt)
            butterflies[i].angularVelocity = min(maxOmega, max(-maxOmega, butterflies[i].angularVelocity))
            butterflies[i].angle += butterflies[i].angularVelocity * dt

            let targetBank = min(1.0, max(-1.0, butterflies[i].angularVelocity / 2.8))
            butterflies[i].bankAngle += (targetBank - butterflies[i].bankAngle) * min(1, dt * 8)

            // Intermittent buoyant glides vs. wingbeat lift
            if butterflies[i].scatterTimer <= 0 && !approachingBlossom && blossoms.isEmpty {
                if butterflies[i].glideTimer > 0 {
                    butterflies[i].glideTimer = max(0, butterflies[i].glideTimer - dt)
                } else {
                    butterflies[i].glideCooldown -= dt
                    if butterflies[i].glideCooldown <= 0 {
                        butterflies[i].glideTimer = 0.45 + 0.20 * (0.5 + 0.5 * sin(butterflies[i].wanderPhase))
                        butterflies[i].glideCooldown = 2.6 + Double((i * 7 + Int(butterflies[i].wanderPhase * 3)) % 18) * 0.1
                    }
                }
            }

            let isGliding = butterflies[i].glideTimer > 0 && butterflies[i].scatterTimer <= 0 && !approachingBlossom
            var liftBuoyancy = 0.0
            if isGliding {
                let targetOpen = 0.90 + 0.05 * sin(butterflies[i].wanderPhase * 4.0)
                butterflies[i].wingOpenness += (targetOpen - butterflies[i].wingOpenness) * min(1, dt * 10)
                butterflies[i].altitude = min(1.0, max(0.20, butterflies[i].altitude - 0.16 * dt))
                targetSpeed *= 0.84
                liftBuoyancy = 8.0 * scale
            } else {
                let flapRate = (butterflies[i].scatterTimer > 0 ? 22.0 : 12.2) * energy
                butterflies[i].wingPhase += dt * flapRate
                let rawWave = 0.8 * sin(butterflies[i].wingPhase) + 0.2 * sin(butterflies[i].wingPhase * 2.0)
                let targetOpen = min(1.0, max(0.14, 0.56 + 0.42 * rawWave))
                butterflies[i].wingOpenness += (targetOpen - butterflies[i].wingOpenness) * min(1, dt * 16)
                let downstroke = max(0.0, -cos(butterflies[i].wingPhase))
                if !approachingBlossom {
                    butterflies[i].altitude = min(1.0, max(0.25, butterflies[i].altitude + (downstroke * 0.42 - 0.14) * dt))
                }
                targetSpeed *= (0.86 + 0.28 * downstroke)
                liftBuoyancy = (10.0 - 24.0 * downstroke) * scale
            }

            butterflies[i].speed += (targetSpeed - butterflies[i].speed) * min(1, dt * 6)
            let desiredVx = cos(butterflies[i].angle) * butterflies[i].speed
            let desiredVy = sin(butterflies[i].angle) * butterflies[i].speed + (approachingBlossom ? 0.0 : liftBuoyancy)
            butterflies[i].velocity.x += (desiredVx - butterflies[i].velocity.x) * min(1, dt * 8)
            butterflies[i].velocity.y += (desiredVy - butterflies[i].velocity.y) * min(1, dt * 8)

            let speedMag = hypot(butterflies[i].velocity.x, butterflies[i].velocity.y)
            if speedMag > 20 {
                let velAngle = atan2(butterflies[i].velocity.y, butterflies[i].velocity.x)
                butterflies[i].angle = CompanionMath.blendAngle(butterflies[i].angle, velAngle, weight: min(1, dt * 3.5))
            }

            butterflies[i].position.x += butterflies[i].velocity.x * dt
            butterflies[i].position.y += butterflies[i].velocity.y * dt
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
        }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            particles[i].velocity.y += 28 * dt
            particles[i].velocity.x *= (1.0 - 1.4 * dt)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    private func nearestBlossomIndex(for point: CGPoint, bias: Int) -> Int {
        if blossoms.count == 1 { return 0 }
        var bestIdx = 0
        var bestScore = Double.greatestFiniteMagnitude
        for (idx, blossom) in blossoms.enumerated() {
            let d = hypot(blossom.position.x - point.x, blossom.position.y - point.y)
            let penalty = (idx % 4 == bias % 4) ? 0.82 : 1.0
            if d * penalty < bestScore {
                bestScore = d * penalty
                bestIdx = idx
            }
        }
        return bestIdx
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        let minX = min(55.0, bounds.width * 0.12)
        let maxX = max(minX, bounds.width - minX)
        let minY = min(60.0, bounds.height * 0.13)
        let maxY = max(minY, bounds.height - minY)
        return CGPoint(
            x: min(maxX, max(minX, point.x)),
            y: min(maxY, max(minY, point.y))
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
