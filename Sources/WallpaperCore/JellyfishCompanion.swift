import CoreGraphics
import Foundation

/// Deep-sea bioluminescent jellyfish drifter simulation (#17).
public struct JellyfishCompanion: Equatable, Sendable {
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
        public static let tentacleCount = 4
        public static let tentacleJoints = 7

        public var species: Species
        public var position: CGPoint
        public var velocity: CGPoint
        public var heading: Double
        public var bellRadius: Double
        public var pulsePhase: Double
        public var pulseSpeed: Double
        public var glowBoost: Double
        public var recoilTimer: Double
        public var wanderPhase: Double
        public var driftFreq: Double
        public var tentacles: [[CGPoint]]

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
            self.bellRadius = bellRadius
            self.pulsePhase = pulsePhase
            self.pulseSpeed = pulseSpeed
            self.glowBoost = 0
            self.recoilTimer = 0
            self.wanderPhase = wanderPhase
            self.driftFreq = driftFreq
            self.tentacles = Self.defaultTentacles(from: position, heading: heading, bellRadius: bellRadius, scale: 1)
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
            let offsets: [Double] = [-0.55, -0.18, 0.18, 0.55]
            return offsets.map { frac in
                let root = CGPoint(
                    x: pos.x + backX * (bellRadius * 0.25 * scale) + perpX * (bellRadius * frac * scale),
                    y: pos.y + backY * (bellRadius * 0.25 * scale) + perpY * (bellRadius * frac * scale)
                )
                return (0..<tentacleJoints).map { j in
                    CGPoint(x: root.x + backX * seg * Double(j),
                            y: root.y + backY * seg * Double(j))
                }
            }
        }
    }

    public private(set) var bounds: CGSize
    public let currentPattern: CurrentPattern
    public let orbitDirection: Double
    public private(set) var jellies: [Jelly]
    public private(set) var plankton: [Plankton]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe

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
        var chosenSpecies = trios[slot % trios.count]
        if slot >= 3 {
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
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        for i in jellies.indices {
            let old = jellies[i].position
            let clamped = clampToSafeArea(old)
            let dx = clamped.x - old.x
            let dy = clamped.y - old.y
            jellies[i].position = clamped
            if abs(dx) > 0.001 || abs(dy) > 0.001 {
                for t in jellies[i].tentacles.indices {
                    for j in jellies[i].tentacles[t].indices {
                        jellies[i].tentacles[t][j].x += dx
                        jellies[i].tentacles[t][j].y += dy
                    }
                }
            }
        }
        for i in plankton.indices {
            plankton[i].position = clampToSafeArea(plankton[i].position)
        }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        let scale = CompanionMath.scaleFactor(for: settings.size)
        var recoiledAny = false

        for i in jellies.indices {
            let dist = hypot(point.x - jellies[i].position.x, point.y - jellies[i].position.y)
            if dist <= jellies[i].bellRadius * 1.35 * scale {
                jellies[i].recoilTimer = 0.85
                jellies[i].glowBoost = 1.0
                let away = atan2(jellies[i].position.y - point.y, jellies[i].position.x - point.x)
                jellies[i].heading = CompanionMath.blendAngle(jellies[i].heading, away, weight: 0.75)
                recoiledAny = true
            }
        }

        if recoiledAny {
            ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 115 * scale, tint: .violet))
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
            ripples.append(CompanionRipple(center: point, duration: 0.95, maxRadius: 86 * scale, tint: .cyan))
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

    public mutating func step(dt rawDt: Double, settings: InteractiveWallpaper) {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))

        for i in plankton.indices {
            plankton[i].age += dt
            plankton[i].position.x += cos(plankton[i].driftAngle + plankton[i].age * 1.2) * 8 * dt
            plankton[i].position.y += sin(plankton[i].driftAngle + plankton[i].age * 0.9) * 6 * dt
        }
        plankton.removeAll { $0.age >= 18.0 }

        let snapshot = jellies
        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        let marginX = min(85.0, bounds.width * 0.16)
        let marginY = min(90.0, bounds.height * 0.17)
        let minDim = min(bounds.width, bounds.height)

        for i in jellies.indices {
            jellies[i].wanderPhase += dt
            jellies[i].glowBoost = max(0, jellies[i].glowBoost - dt * 0.85)
            if jellies[i].recoilTimer > 0 {
                jellies[i].recoilTimer = max(0, jellies[i].recoilTimer - dt)
            }

            let pulseRate = jellies[i].pulseSpeed * energy * (jellies[i].recoilTimer > 0 ? 1.85 : 1.0)
            jellies[i].pulsePhase += dt * pulseRate

            var desiredHeading = jellies[i].heading
            if jellies[i].recoilTimer <= 0 && !plankton.isEmpty {
                let targetIdx = nearestPlanktonIndex(for: jellies[i].position, bias: i)
                let target = plankton[targetIdx].position
                desiredHeading = atan2(target.y - jellies[i].position.y, target.x - jellies[i].position.x)
            } else if jellies[i].recoilTimer <= 0 {
                switch currentPattern {
                case .risingCurrent:
                    let target = -.pi * 0.5 + sin(jellies[i].wanderPhase * jellies[i].driftFreq) * 0.85
                    desiredHeading = CompanionMath.blendAngle(jellies[i].heading, target, weight: 0.45)
                case .gyre:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let tangent = radial + orbitDirection * (.pi * 0.5)
                    let targetR = minDim * (0.28 + 0.06 * Double(i % 2))
                    let pull = min(0.5, max(-0.3, (dist - targetR) / max(1, minDim * 0.4)))
                    desiredHeading = CompanionMath.blendAngle(tangent, radial + .pi, weight: pull)
                case .pendulumDrift:
                    let sway = sin(jellies[i].wanderPhase * jellies[i].driftFreq) * 1.15
                        + cos(jellies[i].wanderPhase * 0.25 + Double(i)) * 0.45
                    desiredHeading = jellies[i].heading + sway * dt * 1.1
                case .floatingBloom:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let outAngle = atan2(dy, dx)
                    let wave = sin(jellies[i].wanderPhase * 0.42 + Double(i) * 0.9)
                    let bloomAngle = wave >= 0 ? outAngle + orbitDirection * 0.65 : outAngle + .pi - orbitDirection * 0.65
                    desiredHeading = CompanionMath.blendAngle(jellies[i].heading, bloomAngle, weight: 0.35)
                }
            }

            // Soft separation between jellies
            for (j, other) in snapshot.enumerated() where j != i {
                let dx = jellies[i].position.x - other.position.x
                let dy = jellies[i].position.y - other.position.y
                let d = hypot(dx, dy)
                let avoid = (jellies[i].bellRadius + other.bellRadius) * 1.45 * scale
                if d > 1 && d < avoid {
                    let away = atan2(dy, dx)
                    desiredHeading = CompanionMath.blendAngle(desiredHeading, away, weight: (avoid - d) / avoid * 0.55)
                }
            }

            // Smooth boundary steering back into view
            let pos = jellies[i].position
            if pos.x < marginX || pos.x > bounds.width - marginX
                || pos.y < marginY || pos.y > bounds.height - marginY {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredHeading = CompanionMath.blendAngle(desiredHeading, inward, weight: 0.72)
            }

            let turnRate = (jellies[i].recoilTimer > 0 ? 3.6 : (!plankton.isEmpty ? 2.4 : 1.3)) * energy
            jellies[i].heading = CompanionMath.stepAngle(from: jellies[i].heading, to: desiredHeading, maxDelta: turnRate * dt)

            // Bell-pulse propulsion: thrust during contraction, coast with water drag
            let contraction = max(0.0, sin(jellies[i].pulsePhase))
            let thrust = (jellies[i].recoilTimer > 0 ? 155.0 : (!plankton.isEmpty ? 95.0 : 62.0)) * energy
            let boost = 14.0 * energy + contraction * contraction * thrust
            let targetVx = cos(jellies[i].heading) * boost
            let targetVy = sin(jellies[i].heading) * boost
            let drag = min(1, dt * 3.2)
            jellies[i].velocity.x += (targetVx - jellies[i].velocity.x) * drag
            jellies[i].velocity.y += (targetVy - jellies[i].velocity.y) * drag

            jellies[i].position.x += jellies[i].velocity.x * dt
            jellies[i].position.y += jellies[i].velocity.y * dt
            jellies[i].position = clampToSafeArea(jellies[i].position)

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

            // Update 4 articulated trailing tentacles
            updateTentacles(for: i, dt: dt, scale: scale)
        }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            particles[i].velocity.x *= (1.0 - 1.2 * dt)
            particles[i].velocity.y *= (1.0 - 1.2 * dt)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    private mutating func updateTentacles(for index: Int, dt: Double, scale: Double) {
        let jelly = jellies[index]
        let r = jelly.bellRadius * scale
        let segLen = Jelly.tentacleSegmentLength(bellRadius: jelly.bellRadius, scale: scale)
        let backX = -cos(jelly.heading)
        let backY = -sin(jelly.heading)
        let perpX = -sin(jelly.heading)
        let perpY = cos(jelly.heading)
        let offsets: [Double] = [-0.55, -0.18, 0.18, 0.55]

        if jellies[index].tentacles.count != Jelly.tentacleCount {
            jellies[index].tentacles = Jelly.defaultTentacles(
                from: jelly.position, heading: jelly.heading, bellRadius: jelly.bellRadius, scale: scale
            )
        }

        for t in 0..<Jelly.tentacleCount {
            if jellies[index].tentacles[t].count != Jelly.tentacleJoints {
                jellies[index].tentacles[t] = Jelly.defaultTentacles(
                    from: jelly.position, heading: jelly.heading, bellRadius: jelly.bellRadius, scale: scale
                )[t]
            }
            let frac = offsets[t]
            let root = CGPoint(
                x: jelly.position.x + backX * (r * 0.25) + perpX * (r * frac),
                y: jelly.position.y + backY * (r * 0.25) + perpY * (r * frac)
            )
            jellies[index].tentacles[t][0] = root

            for joint in 1..<Jelly.tentacleJoints {
                let prev = jellies[index].tentacles[t][joint - 1]
                let cur = jellies[index].tentacles[t][joint]
                var dx = cur.x - prev.x
                var dy = cur.y - prev.y
                let d = hypot(dx, dy)
                if d < 0.0001 {
                    dx = backX
                    dy = backY
                } else {
                    dx /= d
                    dy /= d
                }

                let jointFrac = Double(joint) / Double(Jelly.tentacleJoints - 1)
                let wave = sin(jelly.pulsePhase - jointFrac * 3.1 + Double(t) * 0.8) * (4.0 * jointFrac * scale)
                let driftX = backX * 14 * scale + perpX * wave * 4
                let driftY = backY * 14 * scale + perpY * wave * 4
                let candidate = CGPoint(
                    x: prev.x + dx * segLen + driftX * dt,
                    y: prev.y + dy * segLen + driftY * dt
                )
                let nx = candidate.x - prev.x
                let ny = candidate.y - prev.y
                let nd = hypot(nx, ny)
                if nd < 0.0001 {
                    jellies[index].tentacles[t][joint] = CGPoint(
                        x: prev.x + backX * segLen,
                        y: prev.y + backY * segLen
                    )
                } else {
                    jellies[index].tentacles[t][joint] = CGPoint(
                        x: prev.x + nx / nd * segLen,
                        y: prev.y + ny / nd * segLen
                    )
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
        let minX = min(70.0, bounds.width * 0.14)
        let maxX = max(minX, bounds.width - minX)
        let minY = min(75.0, bounds.height * 0.15)
        let maxY = max(minY, bounds.height - minY)
        return CGPoint(
            x: min(maxX, max(minX, point.x)),
            y: min(maxY, max(minY, point.y))
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}
