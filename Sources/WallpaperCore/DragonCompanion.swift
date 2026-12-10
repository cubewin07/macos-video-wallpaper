import CoreGraphics
import Foundation

/// Sinuous celestial Eastern Dragon simulation with Spirit Pearls & starlight mist (#17).
public struct DragonCompanion: Equatable, Sendable {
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

        public init(position: CGPoint, age: Double = 0, orbitPhase: Double = 0) {
            self.position = position
            self.age = age
            self.orbitPhase = orbitPhase
        }
    }

    public struct TrailMote: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var duration: Double

        public init(position: CGPoint, age: Double = 0, duration: Double = 0.55) {
            self.position = position
            self.age = age
            self.duration = duration
        }
    }

    public private(set) var bounds: CGSize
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

    private var pathPhase: Double
    private var surgeDuration: Double = 1.15
    private var trailAccumulator: Double = 0

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe

        let slot = abs(monitorIndex)
        let elements = Element.allCases
        let patterns = SkyPattern.allCases
        self.element = elements[slot % elements.count]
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
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        let old = position
        position = clampToSafeArea(position)
        let dx = position.x - old.x
        let dy = position.y - old.y
        if abs(dx) > 0.001 || abs(dy) > 0.001 {
            for i in spine.indices {
                spine[i].x += dx
                spine[i].y += dy
            }
        }
        for i in pearls.indices {
            pearls[i].position = clampToSafeArea(pearls[i].position)
        }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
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
            pearls.append(Pearl(position: point, age: 0, orbitPhase: Double(pearls.count) * 1.4))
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

    public mutating func step(dt rawDt: Double, settings: InteractiveWallpaper) {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))

        wanderPhase += dt
        wavePhase += dt * (4.6 + speed * 0.025)

        for i in pearls.indices { pearls[i].age += dt }
        pearls.removeAll { $0.age >= 20.0 }

        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        let marginX = max(95.0, bounds.width * 0.20)
        let marginY = max(95.0, bounds.height * 0.20)
        let minDim = min(bounds.width, bounds.height)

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
        } else if let pearl = pearls.first {
            let dx = pearl.position.x - position.x
            let dy = pearl.position.y - position.y
            let dist = hypot(dx, dy)
            if dist <= 30 * scale {
                let eaten = pearls.removeFirst()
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
            } else {
                desiredAngle = atan2(dy, dx) + sin(wanderPhase * 2.5) * 0.14
                targetSpeed = baseSpeed * 1.65 * energy
                torqueGain = 9.5 * energy
                maxOmega = 2.15 * energy
            }
        } else {
            let lookAheadMin = min(200.0, minDim * 0.28)
            switch skyPattern {
            case .skyWeave:
                let rx = bounds.width * 0.34
                let ry = bounds.height * 0.22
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
                let rx = bounds.width * 0.32
                let ry = bounds.height * 0.28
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
                // Ease on climbs (sin(angle) < 0), accelerate gracefully through dives (sin(angle) > 0)
                targetSpeed = baseSpeed * (0.92 + 0.32 * sin(angle)) * energy
            case .serpentFigureEight:
                let rx = bounds.width * 0.35
                let ry = bounds.height * 0.26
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

        // Continuous quadratic soft boundary steering field
        let leftF = max(0, (marginX - position.x) / marginX)
        let rightF = max(0, (position.x - (bounds.width - marginX)) / marginX)
        let topF = max(0, (marginY - position.y) / marginY)
        let bottomF = max(0, (position.y - (bounds.height - marginY)) / marginY)
        let edgeFactor = min(1.0, hypot(max(leftF, rightF), max(topF, bottomF)))
        if edgeFactor > 0.001 {
            let inward = atan2(center.y - position.y, center.x - position.x)
            desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: edgeFactor * edgeFactor * 0.85)
        }

        // Subtle head-led sinusoidal S-wave carve + damped angular inertia
        let headSlither = sin(wavePhase) * 0.28
        let targetWithSlither = desiredAngle + headSlither
        let angleErr = atan2(sin(targetWithSlither - angle), cos(targetWithSlither - angle))
        angularVelocity += angleErr * torqueGain * dt
        angularVelocity *= exp(-4.8 * dt)
        angularVelocity = min(maxOmega, max(-maxOmega, angularVelocity))
        angle += angularVelocity * dt
        speed += (targetSpeed - speed) * min(1, dt * 5)

        position.x += cos(angle) * speed * dt
        position.y += sin(angle) * speed * dt
        position = clampToOuterBounds(position)

        // Constrain 20-joint sinuous dragon spine with per-joint max bend limit (zero kinks)
        let segLen = segmentSpacing * scale
        if spine.count != Self.segmentCount {
            spine = (0..<Self.segmentCount).map { idx in
                CGPoint(x: position.x - cos(angle) * segLen * Double(idx),
                        y: position.y - sin(angle) * segLen * Double(idx))
            }
        }
        spine[0] = position
        let maxJointBend = 0.28
        for j in 1..<Self.segmentCount {
            let prev = spine[j - 1]
            let cur = spine[j]
            var dx = cur.x - prev.x
            var dy = cur.y - prev.y
            let d = hypot(dx, dy)
            if d < 0.0001 {
                dx = -cos(angle)
                dy = -sin(angle)
            } else {
                dx /= d
                dy /= d
            }
            let perpX = -dy
            let perpY = dx
            let frac = Double(j) / Double(Self.segmentCount - 1)
            let wave = sin(wavePhase - frac * 5.2) * (1.8 + 4.4 * frac) * scale
            let candidate = CGPoint(
                x: prev.x + dx * segLen + perpX * wave * dt * 11,
                y: prev.y + dy * segLen + perpY * wave * dt * 11
            )

            let refAngle: Double
            if j == 1 {
                refAngle = angle + .pi
            } else {
                let prevPrev = spine[j - 2]
                refAngle = atan2(prev.y - prevPrev.y, prev.x - prevPrev.x)
            }
            let candAngle = atan2(candidate.y - prev.y, candidate.x - prev.x)
            let rawBend = atan2(sin(candAngle - refAngle), cos(candAngle - refAngle))
            let clampedBend = min(maxJointBend, max(-maxJointBend, rawBend))
            let finalAngle = refAngle + clampedBend

            spine[j] = CGPoint(
                x: prev.x + cos(finalAngle) * segLen,
                y: prev.y + sin(finalAngle) * segLen
            )
        }

        // Emit luminous starlight mist trail from tail tip at ~30Hz
        trailAccumulator += dt
        if trailAccumulator >= 0.032, let tip = spine.last {
            trailAccumulator = 0
            trail.append(TrailMote(position: tip))
            if trail.count > 32 { trail.removeFirst(trail.count - 32) }
        }

        for i in trail.indices { trail[i].age += dt }
        trail.removeAll { $0.age >= $0.duration }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            particles[i].velocity.y += 32 * dt
            particles[i].velocity.x *= (1.0 - 1.5 * dt)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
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
        let minX = min(75.0, bounds.width * 0.14)
        let maxX = max(minX, bounds.width - minX)
        let minY = min(75.0, bounds.height * 0.14)
        let maxY = max(minY, bounds.height - minY)
        return CGPoint(
            x: min(maxX, max(minX, point.x)),
            y: min(maxY, max(minY, point.y))
        )
    }

    private func clampToOuterBounds(_ point: CGPoint) -> CGPoint {
        let pad = 40.0
        return CGPoint(
            x: min(max(pad, point.x), bounds.width - pad),
            y: min(max(pad, point.y), bounds.height - pad)
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 14 { ripples.removeFirst(ripples.count - 14) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
