import CoreGraphics
import Foundation

/// Sinuous celestial Eastern Dragon simulation with Spirit Pearls & starlight mist (#17).
public struct DragonCompanion: Equatable, Sendable {
    public static let segmentCount = 16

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

    private var waveFreqA: Double
    private var waveFreqB: Double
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
        let spacing = rng.nextDouble(in: 14.5...16.5)

        self.position = start
        self.angle = initialAngle
        self.speed = baseSpd
        self.baseSpeed = baseSpd
        self.segmentSpacing = spacing
        self.wavePhase = rng.nextDouble(in: 0...(2.0 * .pi))
        self.wanderPhase = rng.nextDouble(in: 0...(2.0 * .pi))
        self.surgeTimer = 0
        self.waveFreqA = rng.nextDouble(in: 0.52...0.88)
        self.waveFreqB = rng.nextDouble(in: 0.22...0.45)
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
        let marginX = min(90.0, bounds.width * 0.14)
        let marginY = min(90.0, bounds.height * 0.15)
        let minDim = min(bounds.width, bounds.height)

        var desiredAngle = angle
        var targetSpeed = baseSpeed * energy

        if surgeTimer > 0 {
            surgeTimer = max(0, surgeTimer - dt)
            desiredAngle = angle + sin(wanderPhase * 4.4) * 1.9 * orbitDirection * dt
            targetSpeed = baseSpeed * 1.95 * energy
        } else if let pearl = pearls.first {
            let dx = pearl.position.x - position.x
            let dy = pearl.position.y - position.y
            let dist = hypot(dx, dy)
            if dist <= 30 * scale {
                let eaten = pearls.removeFirst()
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
            }
        } else {
            switch skyPattern {
            case .skyWeave:
                let targetX = center.x + sin(wanderPhase * waveFreqA * 0.85) * (bounds.width * 0.34) * orbitDirection
                let targetY = center.y + sin(wanderPhase * waveFreqB * 2.1) * (bounds.height * 0.28)
                desiredAngle = atan2(targetY - position.y, targetX - position.x)
            case .celestialOrbit:
                let dx = position.x - center.x
                let dy = position.y - center.y
                let radial = atan2(dy, dx)
                let dist = max(1.0, hypot(dx, dy))
                let targetR = minDim * 0.34
                let tangent = radial + orbitDirection * (.pi * 0.5)
                let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.38)))
                desiredAngle = CompanionMath.blendAngle(tangent, radial + .pi, weight: pull)
                    + sin(wanderPhase * 1.4) * 0.25 * dt
            case .cloudDive:
                let targetX = center.x + cos(wanderPhase * 0.45) * (bounds.width * 0.32) * orbitDirection
                let targetY = center.y + sin(wanderPhase * 0.90) * (bounds.height * 0.30)
                desiredAngle = atan2(targetY - position.y, targetX - position.x)
                targetSpeed = baseSpeed * (0.85 + 0.42 * max(0, sin(wanderPhase * 0.90))) * energy
            case .serpentFigureEight:
                let targetX = center.x + sin(wanderPhase * 0.55) * (bounds.width * 0.35) * orbitDirection
                let targetY = center.y + sin(wanderPhase * 1.10) * (bounds.height * 0.26)
                desiredAngle = atan2(targetY - position.y, targetX - position.x)
            }
        }

        // Smooth boundary steering keeping dragon inside screen bounds
        if position.x < marginX || position.x > bounds.width - marginX
            || position.y < marginY || position.y > bounds.height - marginY {
            let inward = atan2(center.y - position.y, center.x - position.x)
            desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: 0.78)
        }

        let turnRate = (surgeTimer > 0 ? 4.2 : (!pearls.isEmpty ? 3.5 : 2.3)) * energy
        angle = CompanionMath.stepAngle(from: angle, to: desiredAngle, maxDelta: turnRate * dt)
        speed += (targetSpeed - speed) * min(1, dt * 5)

        position.x += cos(angle) * speed * dt
        position.y += sin(angle) * speed * dt
        position = clampToSafeArea(position)

        // Constrain 16-joint sinuous dragon spine
        let segLen = segmentSpacing * scale
        if spine.count != Self.segmentCount {
            spine = (0..<Self.segmentCount).map { idx in
                CGPoint(x: position.x - cos(angle) * segLen * Double(idx),
                        y: position.y - sin(angle) * segLen * Double(idx))
            }
        }
        spine[0] = position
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
            let nx = candidate.x - prev.x
            let ny = candidate.y - prev.y
            let nd = hypot(nx, ny)
            if nd < 0.0001 {
                spine[j] = CGPoint(x: prev.x - cos(angle) * segLen, y: prev.y - sin(angle) * segLen)
            } else {
                spine[j] = CGPoint(x: prev.x + nx / nd * segLen, y: prev.y + ny / nd * segLen)
            }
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

    private mutating func pruneLists() {
        if ripples.count > 14 { ripples.removeFirst(ripples.count - 14) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
