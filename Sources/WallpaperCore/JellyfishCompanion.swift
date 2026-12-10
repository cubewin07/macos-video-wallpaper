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
        let marginX = max(90.0, bounds.width * 0.22)
        let marginY = max(90.0, bounds.height * 0.22)
        let minDim = min(bounds.width, bounds.height)

        for i in jellies.indices {
            jellies[i].wanderPhase += dt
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

            var desiredHeading = jellies[i].heading
            if let recoilHeading = jellies[i].recoilHeading, jellies[i].recoilTimer > 0 {
                desiredHeading = recoilHeading
            } else if !plankton.isEmpty {
                let targetIdx = nearestPlanktonIndex(for: jellies[i].position, bias: i)
                let target = plankton[targetIdx].position
                desiredHeading = atan2(target.y - jellies[i].position.y, target.x - jellies[i].position.x)
            } else {
                switch currentPattern {
                case .risingCurrent:
                    let pos = jellies[i].position
                    let sway = sin(jellies[i].wanderPhase * jellies[i].driftFreq + Double(i) * 1.1)
                    if pos.y > bounds.height * 0.42 {
                        desiredHeading = -.pi * 0.5 + sway * 0.72 + orbitDirection * 0.22
                    } else {
                        desiredHeading = (orbitDirection > 0 ? -0.15 : .pi + 0.15) + sway * 0.55
                    }
                case .gyre:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let tangent = radial + orbitDirection * (.pi * 0.5)
                    let targetR = minDim * (0.28 + 0.06 * Double(i % 2))
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.40)))
                    let radialTarget = pull >= 0 ? radial + .pi : radial
                    desiredHeading = CompanionMath.blendAngle(tangent, radialTarget, weight: abs(pull))
                case .pendulumDrift:
                    let targetX = center.x + sin(jellies[i].wanderPhase * jellies[i].driftFreq + Double(i)) * (bounds.width * 0.32)
                    let targetY = center.y + cos(jellies[i].wanderPhase * 0.35 + Double(i) * 1.3) * (bounds.height * 0.24)
                    desiredHeading = atan2(targetY - jellies[i].position.y, targetX - jellies[i].position.x)
                case .floatingBloom:
                    let dx = jellies[i].position.x - center.x
                    let dy = jellies[i].position.y - center.y
                    let outAngle = atan2(dy, dx)
                    let wave = sin(jellies[i].wanderPhase * 0.36 + Double(i) * 1.1)
                    let bloomAngle = wave >= 0
                        ? outAngle + orbitDirection * 0.85
                        : outAngle + .pi - orbitDirection * 0.85
                    desiredHeading = bloomAngle
                }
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
            let leftF = max(0, (marginX - pos.x) / marginX)
            let rightF = max(0, (pos.x - (bounds.width - marginX)) / marginX)
            let topF = max(0, (marginY - pos.y) / marginY)
            let bottomF = max(0, (pos.y - (bounds.height - marginY)) / marginY)
            let edgeFactor = min(1.0, hypot(max(leftF, rightF), max(topF, bottomF)))
            if edgeFactor > 0.001 {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredHeading = CompanionMath.blendAngle(desiredHeading, inward, weight: edgeFactor * edgeFactor * 0.88)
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

            // Jet propulsion during squeeze + viscous forward glide & lateral water-drag damping
            let thrust = (jellies[i].recoilTimer > 0 ? 185.0 : (!plankton.isEmpty ? 120.0 : 85.0)) * energy
            let fwdX = cos(jellies[i].heading)
            let fwdY = sin(jellies[i].heading)
            let perpX = -fwdY
            let perpY = fwdX

            jellies[i].velocity.x += fwdX * (jetPulse * thrust * 2.4 + 10.0 * energy) * dt
            jellies[i].velocity.y += fwdY * (jetPulse * thrust * 2.4 + 10.0 * energy) * dt

            let vFwd = jellies[i].velocity.x * fwdX + jellies[i].velocity.y * fwdY
            let vLat = jellies[i].velocity.x * perpX + jellies[i].velocity.y * perpY
            let dampedFwd = vFwd * exp(-1.65 * dt)
            let dampedLat = vLat * exp(-4.8 * dt)
            jellies[i].velocity = CGPoint(
                x: fwdX * dampedFwd + perpX * dampedLat,
                y: fwdY * dampedFwd + perpY * dampedLat
            )

            jellies[i].position.x += jellies[i].velocity.x * dt
            jellies[i].position.y += jellies[i].velocity.y * dt
            jellies[i].position = clampToOuterBounds(jellies[i].position)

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
        let fwdX = cos(jelly.heading)
        let fwdY = sin(jelly.heading)
        let backX = -fwdX
        let backY = -fwdY
        let perpX = -fwdY
        let perpY = fwdX
        let offsets: [Double] = [-0.68, -0.34, -0.14, 0.14, 0.34, 0.68]
        let rimFactor = 1.0 - 0.16 * jelly.bellContraction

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
                x: jelly.position.x + backX * (r * 0.22) + perpX * (r * frac * rimFactor),
                y: jelly.position.y + backY * (r * 0.22) + perpY * (r * frac * rimFactor)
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

                let localPerpX = -dy
                let localPerpY = dx
                let jointFrac = Double(joint) / Double(Jelly.tentacleJoints - 1)
                let wave = sin(jelly.pulsePhase - jointFrac * 3.2 + Double(t) * 0.85) * (10.0 * jointFrac * scale)
                let driftX = localPerpX * wave * dt
                let driftY = localPerpY * wave * dt + (4.0 * scale * dt)
                let candidate = CGPoint(
                    x: prev.x + dx * segLen + driftX,
                    y: prev.y + dy * segLen + driftY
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

    private func clampToOuterBounds(_ point: CGPoint) -> CGPoint {
        let pad = 35.0
        return CGPoint(
            x: min(max(pad, point.x), bounds.width - pad),
            y: min(max(pad, point.y), bounds.height - pad)
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}
