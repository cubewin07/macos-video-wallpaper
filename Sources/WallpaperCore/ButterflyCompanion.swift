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
        public var angle: Double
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
        public var sparkleTimer: Double
        fileprivate var hoverCooldown: Double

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
            self.angle = angle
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
            self.sparkleTimer = 0
            self.hoverCooldown = 4.0 + Double(abs(Int(wingPhase * 10)) % 5)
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
                butterflies[i].perchTimer = 0
                butterflies[i].perchBlossomID = nil
                let away = atan2(butterflies[i].position.y - point.y, butterflies[i].position.x - point.x)
                butterflies[i].angle = CompanionMath.blendAngle(butterflies[i].angle, away, weight: 0.8) + (i % 2 == 0 ? 0.45 : -0.45)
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
        let marginX = min(70.0, bounds.width * 0.13)
        let marginY = min(75.0, bounds.height * 0.14)
        let minDim = min(bounds.width, bounds.height)

        for i in butterflies.indices {
            butterflies[i].wanderPhase += dt
            butterflies[i].sparkleTimer += dt

            if butterflies[i].scatterTimer > 0 {
                butterflies[i].scatterTimer = max(0, butterflies[i].scatterTimer - dt)
                butterflies[i].angle += orbitDirection * (2.6 + Double(i % 2) * 0.9) * dt
                butterflies[i].speed = butterflies[i].baseSpeed * 2.25 * energy
                butterflies[i].wingPhase += dt * 26.0 * energy
                butterflies[i].position.x += cos(butterflies[i].angle) * butterflies[i].speed * dt
                butterflies[i].position.y += sin(butterflies[i].angle) * butterflies[i].speed * dt
                butterflies[i].position = clampToSafeArea(butterflies[i].position)

                if butterflies[i].sparkleTimer >= 0.09 {
                    butterflies[i].sparkleTimer = 0
                    particles.append(CompanionParticle(
                        position: butterflies[i].position,
                        velocity: CGPoint(x: -cos(butterflies[i].angle) * 22, y: -10),
                        age: 0, duration: 0.65, size: 7 * scale, kind: .sparkle
                    ))
                }
                continue
            }

            if butterflies[i].perchTimer > 0 {
                butterflies[i].perchTimer = max(0, butterflies[i].perchTimer - dt)
                butterflies[i].speed = 0
                butterflies[i].wingPhase += dt * 3.8
                if let bid = butterflies[i].perchBlossomID,
                   let blossom = blossoms.first(where: { $0.id == bid }) {
                    let bob = sin(butterflies[i].wanderPhase * 2.0) * 2.0 * scale
                    butterflies[i].position = CGPoint(x: blossom.position.x, y: blossom.position.y - 4 * scale + bob)
                }
                if butterflies[i].perchTimer == 0 {
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].hoverCooldown = 6.0
                }
                continue
            }

            var desiredAngle = butterflies[i].angle
            var targetSpeed = butterflies[i].baseSpeed * energy

            if !blossoms.isEmpty {
                let targetIdx = nearestBlossomIndex(for: butterflies[i].position, bias: i)
                let blossom = blossoms[targetIdx]
                let dx = blossom.position.x - butterflies[i].position.x
                let dy = blossom.position.y - butterflies[i].position.y
                let dist = hypot(dx, dy)
                if dist <= 22 * scale {
                    butterflies[i].perchTimer = 2.4
                    butterflies[i].perchBlossomID = blossom.id
                    butterflies[i].speed = 0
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
                desiredAngle = atan2(dy, dx) + sin(butterflies[i].wanderPhase * 3.2) * 0.25
                targetSpeed = butterflies[i].baseSpeed * 1.45 * energy
            } else {
                switch flightPattern {
                case .meadowSwoop:
                    let flutter = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA) * 1.5
                        + cos(butterflies[i].wanderPhase * butterflies[i].wanderFreqB + Double(i)) * 0.85
                    desiredAngle = butterflies[i].angle + flutter * dt * 1.5
                case .spiralDance:
                    let dx = butterflies[i].position.x - center.x
                    let dy = butterflies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let targetR = minDim * (0.24 + 0.08 * sin(butterflies[i].wanderPhase * 0.7 + Double(i)))
                    let tangent = radial + orbitDirection * (.pi * 0.5)
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.35)))
                    desiredAngle = CompanionMath.blendAngle(tangent, radial + .pi, weight: pull)
                        + sin(butterflies[i].wanderPhase * 2.2) * 0.45 * dt
                case .breezeDrift:
                    let breezeHeading = orbitDirection > 0 ? -0.25 : .pi + 0.25
                    let wave = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA + Double(i)) * 1.1
                    desiredAngle = CompanionMath.blendAngle(butterflies[i].angle, breezeHeading + wave * 0.7, weight: 0.4)
                    targetSpeed = butterflies[i].baseSpeed * (0.85 + 0.35 * sin(butterflies[i].wanderPhase * 0.6)) * energy
                case .gardenWeave:
                    butterflies[i].hoverCooldown -= dt
                    if butterflies[i].hoverCooldown <= 0 {
                        butterflies[i].perchTimer = 1.2
                        butterflies[i].perchBlossomID = nil
                        butterflies[i].hoverCooldown = 6.5
                        continue
                    }
                    let weave = sin(butterflies[i].wanderPhase * 1.15 + Double(i)) * 1.25 + butterflies[i].turnBias * 0.45
                    desiredAngle = butterflies[i].angle + weave * dt * 1.4
                }
            }

            // Soft separation from sibling butterflies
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

            // Smooth boundary steering back into view
            let pos = butterflies[i].position
            if pos.x < marginX || pos.x > bounds.width - marginX
                || pos.y < marginY || pos.y > bounds.height - marginY {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: 0.80)
            }

            let turnRate = (!blossoms.isEmpty ? 4.4 : 2.8) * energy
            butterflies[i].angle = CompanionMath.stepAngle(from: butterflies[i].angle, to: desiredAngle, maxDelta: turnRate * dt)
            butterflies[i].speed += (targetSpeed - butterflies[i].speed) * min(1, dt * 6)

            // Gentle fluttering vertical bob perpendicular to heading
            let bobSpeed = sin(butterflies[i].wingPhase) * 18 * scale
            let perpX = -sin(butterflies[i].angle)
            let perpY = cos(butterflies[i].angle)
            butterflies[i].position.x += (cos(butterflies[i].angle) * butterflies[i].speed + perpX * bobSpeed) * dt
            butterflies[i].position.y += (sin(butterflies[i].angle) * butterflies[i].speed + perpY * bobSpeed) * dt
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
            butterflies[i].wingPhase += dt * (11.5 + butterflies[i].speed * 0.055)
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
