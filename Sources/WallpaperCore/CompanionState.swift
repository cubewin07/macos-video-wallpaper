import CoreGraphics
import Foundation

/// Expanding click/splash/landing ring shared by desktop companions (#17).
public struct CompanionRipple: Equatable, Sendable {
    public enum Tint: String, Equatable, Sendable {
        case gold
        case cyan
        case pink
        case water
        case violet
        case emerald
        case amber
        case rose
    }

    public var center: CGPoint
    public var age: Double
    public var duration: Double
    public var maxRadius: Double
    public var tint: Tint

    public init(center: CGPoint, age: Double = 0, duration: Double = 0.85, maxRadius: Double = 90, tint: Tint = .gold) {
        self.center = center
        self.age = age
        self.duration = duration
        self.maxRadius = maxRadius
        self.tint = tint
    }
}

/// Particle emitted during companion interactions (hearts, stars, splashes, bubbles, sleep Zzz).
public struct CompanionParticle: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case heart
        case star
        case sparkle
        case dust
        case bubble
        case droplet
        case zzz
        case alert
        case petal
        case glow
        case ember
    }

    public var position: CGPoint
    public var velocity: CGPoint
    public var age: Double
    public var duration: Double
    public var size: Double
    public var kind: Kind

    public init(position: CGPoint, velocity: CGPoint = .zero, age: Double = 0,
                duration: Double = 0.9, size: Double = 10, kind: Kind) {
        self.position = position
        self.velocity = velocity
        self.age = age
        self.duration = duration
        self.size = size
        self.kind = kind
    }
}

/// Click-interactive Kitsune / Spirit Fox simulation in display-local top-left coordinates (#17).
public struct FoxCompanion: Equatable, Sendable {
    public static let tailJointCount = 8

    public enum Coat: String, CaseIterable, Equatable, Sendable {
        case amber
        case arctic
        case sakura
        case midnight
        case golden
    }

    public enum Activity: String, Equatable, Sendable {
        case idle
        case alert
        case running
        case pouncing
        case celebrating
        case petted
        case flipping
        case zoomies
        case wandering
        case sleeping
        case waking
    }

    public struct Lure: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double

        public init(position: CGPoint, age: Double = 0) {
            self.position = position
            self.age = age
        }
    }

    public struct TrailPoint: Equatable, Sendable {
        public var position: CGPoint
        public var age: Double
        public var duration: Double

        public init(position: CGPoint, age: Double = 0, duration: Double = 0.42) {
            self.position = position
            self.age = age
            self.duration = duration
        }
    }

    public private(set) var bounds: CGSize
    public var coat: Coat
    public var position: CGPoint
    public var velocity: CGPoint
    public var facing: Double
    public var facingSmooth: Double
    public var bodyPitch: Double
    public private(set) var activity: Activity
    public private(set) var activityTime: Double
    public private(set) var idleSinceClick: Double
    public var jumpHeight: Double
    public var flipAngle: Double
    public var squashX: Double
    public var squashY: Double
    public var stridePhase: Double
    public var tailPhase: Double
    public var breathePhase: Double
    public var blinkTimer: Double
    public var isBlinking: Bool
    public var lookTarget: CGPoint?
    public private(set) var lures: [Lure]
    public private(set) var tailSpine: [CGPoint]
    public private(set) var trail: [TrailPoint]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]

    private var wanderTarget: CGPoint?
    private var pounceStart: CGPoint = .zero
    private var pounceTarget: CGPoint = .zero
    private var zoomCenter: CGPoint = .zero
    private var zoomDirection: Double = 1
    private var flipDirection: Double = 1
    private var recentPetTimer: Double = 0
    private var wanderCounter: Int = 0
    private var wanderInterval: Double = 7.5
    private var sleepThreshold: Double = 18.0
    private var wanderAngleStep: Double = 2.39996
    private var wanderAngleOffset: Double = 0
    private var dustAccumulator: Double = 0
    private var trailAccumulator: Double = 0
    private var sleepZAccumulator: Double = 0
    /// Spring-damped body compression (`+` squashes, `-` stretches) and its rate, excited by landing impacts.
    private var squashDeflection: Double = 0
    private var squashVelocity: Double = 0
    /// Per-joint tail velocities (points/s) so the plume keeps momentum, overshoots, and settles.
    private var tailVelocity: [CGPoint] = []
    /// True while the tail is curled for sleep; the first awake update starts the chain from rest.
    private var tailCurled = false

    /// Gravity for every leap, in points/s² at scale 1: one constant, so apex height sets airtime.
    static let leapGravity = 2000.0

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        let coats = Coat.allCases
        let slot = abs(monitorIndex)
        let selectedCoat: Coat
        let start: CGPoint
        let initialFacing: Double
        let initialWanderCounter: Int
        let initialWanderInterval: Double
        let initialSleepThreshold: Double
        let initialAngleStep: Double
        let initialAngleOffset: Double
        let initialBreathe: Double
        let initialTail: Double

        if monitorIndex == 0 && seed == 0 {
            selectedCoat = .amber
            start = CGPoint(x: safe.width * 0.5, y: safe.height * 0.68)
            initialFacing = 1
            initialWanderCounter = 0
            initialWanderInterval = 7.5
            initialSleepThreshold = 18.0
            initialAngleStep = 2.39996
            initialAngleOffset = 0
            initialBreathe = 0
            initialTail = 0
        } else {
            var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0xF0C5)
            selectedCoat = coats[slot % coats.count]
            let xSpan = (slot % 2 == 0) ? rng.nextDouble(in: 0.26...0.52) : rng.nextDouble(in: 0.48...0.74)
            let ySpan = rng.nextDouble(in: 0.56...0.76)
            start = CGPoint(x: safe.width * xSpan, y: safe.height * ySpan)
            initialFacing = (slot % 2 == 0) ? 1 : -1
            initialWanderCounter = rng.nextInt(in: 0...11)
            initialWanderInterval = rng.nextDouble(in: 4.8...8.4)
            initialSleepThreshold = rng.nextDouble(in: 17.0...25.0)
            let dir = (slot % 2 == 0) ? 1.0 : -1.0
            initialAngleStep = dir * rng.nextDouble(in: 1.95...2.85)
            initialAngleOffset = rng.nextDouble(in: 0...(2.0 * .pi))
            initialBreathe = rng.nextDouble(in: 0...(2.0 * .pi))
            initialTail = rng.nextDouble(in: 0...(2.0 * .pi))
        }

        self.bounds = safe
        self.coat = selectedCoat
        self.position = start
        self.velocity = .zero
        self.facing = initialFacing
        self.facingSmooth = initialFacing
        self.bodyPitch = 0
        self.activity = .idle
        self.activityTime = 0
        self.idleSinceClick = 0
        self.jumpHeight = 0
        self.flipAngle = 0
        self.squashX = 1
        self.squashY = 1
        self.stridePhase = 0
        self.tailPhase = initialTail
        self.breathePhase = initialBreathe
        self.blinkTimer = 0
        self.isBlinking = false
        self.lookTarget = nil
        self.lures = []
        self.tailSpine = Self.defaultTailSpine(from: start, facing: initialFacing, scale: 1)
        self.trail = []
        self.ripples = []
        self.particles = []
        self.wanderCounter = initialWanderCounter
        self.wanderInterval = initialWanderInterval
        self.sleepThreshold = initialSleepThreshold
        self.wanderAngleStep = initialAngleStep
        self.wanderAngleOffset = initialAngleOffset
    }

    private static func defaultTailSpine(from pos: CGPoint, facing: Double, scale: Double) -> [CGPoint] {
        let hip = CGPoint(x: pos.x - 20 * facing * scale, y: pos.y + 6 * scale)
        let seg = 9.5 * scale
        return (0..<tailJointCount).map { idx in
            CGPoint(x: hip.x - facing * seg * Double(idx) * 0.92,
                    y: hip.y - seg * Double(idx) * 0.34)
        }
    }

    /// Maps `InteractiveWallpaper.size` (`140...600`, default `320`) smoothly onto `0.65...1.45` (`1.0` at `320`).
    public static func scaleFactor(for sizeSetting: Double) -> Double {
        CompanionMath.scaleFactor(for: sizeSetting)
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        let old = position
        position = clampToSafeArea(position)
        let dx = position.x - old.x
        let dy = position.y - old.y
        if abs(dx) > 0.001 || abs(dy) > 0.001 {
            for i in tailSpine.indices {
                tailSpine[i].x += dx
                tailSpine[i].y += dy
            }
        }
        if let target = wanderTarget { wanderTarget = clampToSafeArea(target) }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        idleSinceClick = 0
        lookTarget = point
        let scale = Self.scaleFactor(for: settings.size)
        let hitCenter = CGPoint(x: position.x, y: position.y - 12 * scale)
        let hitRadius = 58 * scale
        let dist = hypot(point.x - hitCenter.x, point.y - hitCenter.y)

        if dist <= hitRadius {
            if activity == .sleeping {
                enter(.waking)
                ripples.append(CompanionRipple(center: point, duration: 0.75, maxRadius: 75 * scale, tint: .gold))
                spawnParticle(at: CGPoint(x: position.x, y: position.y - 52 * scale),
                              vx: 0, vy: -32, duration: 0.85, size: 15 * scale, kind: .alert)
                spawnBurst(at: hitCenter, count: 4, kind: .sparkle, speed: 65 * scale, size: 10 * scale)
            } else if activity == .flipping {
                zoomCenter = clampToSafeArea(position)
                enter(.zoomies)
                ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 120 * scale, tint: .cyan))
                spawnBurst(at: hitCenter, count: 6, kind: .sparkle, speed: 120 * scale, size: 12 * scale)
                spawnBurst(at: hitCenter, count: 4, kind: .star, speed: 95 * scale, size: 12 * scale)
            } else if activity == .petted || recentPetTimer > 0 {
                enter(.flipping)
                recentPetTimer = 0
                ripples.append(CompanionRipple(center: point, duration: 0.85, maxRadius: 110 * scale, tint: .gold))
                spawnBurst(at: hitCenter, count: 5, kind: .star, speed: 95 * scale, size: 13 * scale)
                spawnBurst(at: hitCenter, count: 3, kind: .heart, speed: 75 * scale, size: 12 * scale)
            } else {
                enter(.petted)
                recentPetTimer = 1.4
                ripples.append(CompanionRipple(center: point, duration: 0.80, maxRadius: 85 * scale, tint: .pink))
                for i in 0..<4 {
                    let spread = Double(i) - 1.5
                    spawnParticle(
                        at: CGPoint(x: position.x + spread * 14 * scale, y: position.y - 36 * scale),
                        vx: spread * 14, vy: -52 - Double(i % 2) * 18,
                        duration: 1.05, size: 13 * scale, kind: .heart
                    )
                }
            }
            pruneLists()
            return
        }

        // Bare desktop click away from the fox -> drop a firefly lure (queue up to 5)!
        lures.append(Lure(position: point, age: 0))
        if lures.count > 5 { lures.removeFirst(lures.count - 5) }
        ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 88 * scale, tint: .gold))

        if abs(point.x - position.x) > 4 {
            facing = point.x >= position.x ? 1 : -1
        }

        switch activity {
        case .sleeping, .waking:
            if activity == .sleeping {
                enter(.waking)
                spawnParticle(at: CGPoint(x: position.x, y: position.y - 48 * scale),
                              vx: 0, vy: -30, duration: 0.75, size: 15 * scale, kind: .alert)
            }
        case .running:
            spawnBurst(at: CGPoint(x: position.x, y: position.y + 18 * scale),
                       count: 3, kind: .dust, speed: 45 * scale, size: 10 * scale)
        case .pouncing, .flipping, .zoomies:
            break
        case .idle, .alert, .celebrating, .petted, .wandering:
            enter(.alert)
            spawnParticle(at: CGPoint(x: position.x, y: position.y - 54 * scale),
                          vx: 0, vy: -28, duration: 0.65, size: 15 * scale, kind: .alert)
        }
        pruneLists()
    }

    public mutating func step(dt rawDt: Double, settings: InteractiveWallpaper) {
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = Self.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))
        let previousTime = activityTime

        activityTime += dt
        recentPetTimer = max(0, recentPetTimer - dt)
        breathePhase += dt * (activity == .sleeping ? 1.8 : 2.8)
        let tailRate: Double = switch activity {
        case .petted, .celebrating: 10.5
        case .running, .pouncing, .flipping, .zoomies: 9.0
        case .sleeping: 1.2
        default: 3.4
        }
        tailPhase += dt * tailRate

        // Smooth facing transition so turns look fluid without collapsing below 55% width
        facingSmooth += (facing - facingSmooth) * min(1, dt * 18)
        if abs(facingSmooth) < 0.55 {
            facingSmooth = facing >= 0 ? 0.55 : -0.55
        }

        // Periodic subtle eye blink when awake
        blinkTimer += dt
        if isBlinking {
            if blinkTimer >= 0.14 {
                isBlinking = false
                blinkTimer = 0
            }
        } else if blinkTimer >= 3.6 {
            isBlinking = true
            blinkTimer = 0
        }

        for i in lures.indices { lures[i].age += dt }
        advanceEffects(dt: dt)

        var targetPitch = 0.0
        // Rest compression the squash spring settles toward, plus a rhythmic gait term layered on top
        var squashTarget = 0.0
        var gaitSquash = 0.0

        switch activity {
        case .waking:
            // Small ballistic hop out of the nap
            slide(dt: dt, friction: 12, scale: scale)
            let leap = Self.leap(apex: 26, scale: scale)
            let t = min(activityTime, leap.duration)
            jumpHeight = Self.leapHeight(at: t, leap: leap, scale: scale)
            targetPitch = -0.15 * sin(t / leap.duration * .pi * 2)
            squashTarget = -0.05
            flipAngle = 0
            if activityTime >= leap.duration {
                jumpHeight = 0
                land(impactSpeed: leap.launchSpeed, scale: scale)
                if !lures.isEmpty {
                    enter(.running)
                } else {
                    enter(.idle)
                }
            }

        case .alert:
            // Crouch in anticipation while any leftover momentum skids out
            slide(dt: dt, friction: 7, scale: scale)
            let duration = lures.count > 1 ? 0.10 : 0.20
            squashTarget = 0.12
            jumpHeight = 0
            targetPitch = 0.10
            flipAngle = 0
            if activityTime >= duration {
                if !lures.isEmpty {
                    enter(.running)
                } else {
                    enter(.idle)
                }
            }

        case .running:
            guard let target = lures.first?.position else {
                enter(.idle)
                break
            }
            let dx = target.x - position.x
            let dy = target.y - position.y
            let dist = hypot(dx, dy)
            if abs(dx) > 3 { facing = dx >= 0 ? 1 : -1 }

            let pounceReach = 72 * scale
            if dist <= pounceReach {
                pounceStart = position
                pounceTarget = clampToSafeArea(target)
                enter(.pouncing)
                break
            }

            let speed = 420 * energy
            let desiredVx = (dx / dist) * speed
            let desiredVy = (dy / dist) * speed
            let steerBlend = 1 - exp(-dt * 10.5)
            velocity.x += (desiredVx - velocity.x) * steerBlend
            velocity.y += (desiredVy - velocity.y) * steerBlend

            // Prevent overshooting past pounce radius on fast ticks
            let stepMag = hypot(velocity.x, velocity.y) * dt
            if stepMag > dist - pounceReach * 0.45 && dist > pounceReach {
                let scaleStep = (dist - pounceReach * 0.45) / max(0.001, stepMag)
                position.x += velocity.x * dt * scaleStep
                position.y += velocity.y * dt * scaleStep
            } else {
                position.x += velocity.x * dt
                position.y += velocity.y * dt
            }

            stridePhase += dt * 16.0 * energy
            jumpHeight = pow(sin(stridePhase), 2) * 16 * scale
            targetPitch = min(0.28, max(-0.28, cos(stridePhase) * 0.18 + (velocity.y / speed) * 0.22))
            gaitSquash = 0.085 * sin(stridePhase * 2.0)

            dustAccumulator += dt
            if dustAccumulator >= 0.085 {
                dustAccumulator = 0
                spawnParticle(
                    at: CGPoint(x: position.x - facing * 18 * scale, y: position.y + 18 * scale),
                    vx: -facing * 26, vy: -14, duration: 0.45, size: 10 * scale, kind: .dust
                )
            }

        case .pouncing:
            // Ballistic mousing leap: constant ground speed under one gravity, nose tracking the arc
            let leap = Self.leap(apex: 50, scale: scale)
            let t = min(activityTime, leap.duration)
            let progress = t / leap.duration
            velocity = CGPoint(x: (pounceTarget.x - pounceStart.x) / leap.duration,
                               y: (pounceTarget.y - pounceStart.y) / leap.duration)
            position = CGPoint(
                x: pounceStart.x + (pounceTarget.x - pounceStart.x) * progress,
                y: pounceStart.y + (pounceTarget.y - pounceStart.y) * progress
            )
            jumpHeight = Self.leapHeight(at: t, leap: leap, scale: scale)
            targetPitch = -0.34 * (1.0 - 2.0 * progress)
            squashTarget = -0.12 + 0.24 * progress
            flipAngle = 0
            if activityTime >= leap.duration {
                jumpHeight = 0
                // Paws plant: most ground speed is lost on touchdown, the rest skids out
                velocity.x *= 0.35
                velocity.y *= 0.35
                land(impactSpeed: leap.launchSpeed, scale: scale)
                if !lures.isEmpty {
                    let caught = lures.removeFirst()
                    ripples.append(CompanionRipple(center: caught.position, duration: 0.75, maxRadius: 85 * scale, tint: .gold))
                    spawnBurst(at: caught.position, count: 8, kind: .sparkle, speed: 100 * scale, size: 11 * scale)
                    spawnBurst(at: caught.position, count: 4, kind: .star, speed: 70 * scale, size: 11 * scale)
                }
                if !lures.isEmpty {
                    enter(.running)
                } else {
                    enter(.celebrating)
                }
            }

        case .celebrating:
            // Three quick ballistic hops, each landing compressing the body, then a short settle
            slide(dt: dt, friction: 9, scale: scale)
            let hop = Self.leap(apex: 20, scale: scale)
            let hops = 3
            let hopsEnd = hop.duration * Double(hops)
            if activityTime < hopsEnd {
                let t = activityTime.truncatingRemainder(dividingBy: hop.duration)
                jumpHeight = Self.leapHeight(at: t, leap: hop, scale: scale)
                targetPitch = -0.10 * (1.0 - 2.0 * t / hop.duration)
            } else {
                jumpHeight = 0
            }
            let landedBefore = min(hops, Int(previousTime / hop.duration))
            let landedNow = min(hops, Int(activityTime / hop.duration))
            if landedNow > landedBefore {
                land(impactSpeed: hop.launchSpeed, scale: scale)
            }
            flipAngle = 0
            if activityTime >= hopsEnd + 0.25 {
                jumpHeight = 0
                enter(.idle)
            }

        case .petted:
            slide(dt: dt, friction: 9, scale: scale)
            let progress = min(1, activityTime / 1.25)
            squashTarget = 0.08
            gaitSquash = 0.05 * sin(progress * .pi * 6.0)
            jumpHeight = 0
            flipAngle = 0
            if progress >= 1 {
                enter(.idle)
            }

        case .flipping:
            slide(dt: dt, friction: 6, scale: scale)
            let leap = Self.leap(apex: 95, scale: scale)
            let t = min(activityTime, leap.duration)
            let progress = t / leap.duration
            let eased = progress * progress * (3.0 - 2.0 * progress)
            jumpHeight = Self.leapHeight(at: t, leap: leap, scale: scale)
            flipAngle = eased * 2.0 * .pi * flipDirection
            // Tuck tight through the rotation, open up again for the landing
            squashTarget = 0.10 * sin(progress * .pi)
            if activityTime >= leap.duration {
                jumpHeight = 0
                flipAngle = 0
                land(impactSpeed: leap.launchSpeed, scale: scale)
                ripples.append(CompanionRipple(center: position, duration: 0.70, maxRadius: 72 * scale, tint: .gold))
                spawnBurst(at: position, count: 6, kind: .sparkle, speed: 75 * scale, size: 10 * scale)
                enter(.idle)
            }

        case .zoomies:
            let progress = min(1, activityTime / 1.35)
            let easedProgress = progress - 0.05 * sin(progress * 2.0 * .pi)
            let theta = easedProgress * 2.0 * .pi
            let rx = min(bounds.width * 0.20, 175 * scale)
            let ry = min(bounds.height * 0.14, 78 * scale)
            let targetPos = clampToSafeArea(CGPoint(
                x: zoomCenter.x + sin(theta) * rx * zoomDirection,
                y: zoomCenter.y + sin(theta * 2.0) * ry * 0.65
            ))
            let dx = targetPos.x - position.x
            let dy = targetPos.y - position.y
            velocity = CGPoint(x: dx / dt, y: dy / dt)
            if abs(dx) > 0.5 { facing = dx >= 0 ? 1 : -1 }
            position = targetPos
            stridePhase += dt * 20.0 * energy
            jumpHeight = pow(sin(stridePhase), 2) * 18 * scale
            targetPitch = min(0.28, max(-0.28, (dy / max(1, abs(dx) + abs(dy))) * 0.35))
            gaitSquash = 0.07 * sin(stridePhase * 2.0)
            if progress >= 1 {
                // Brake hard out of the last lap and skid into the celebration
                velocity.x *= 0.45
                velocity.y *= 0.45
                jumpHeight = 0
                squashVelocity += 1.2
                spawnBurst(at: position, count: 8, kind: .star, speed: 90 * scale, size: 11 * scale)
                if !lures.isEmpty {
                    enter(.running)
                } else {
                    enter(.celebrating)
                }
            }

        case .wandering:
            guard let target = wanderTarget else {
                enter(.idle)
                break
            }
            if !lures.isEmpty {
                enter(.alert)
                break
            }
            let dx = target.x - position.x
            let dy = target.y - position.y
            let dist = hypot(dx, dy)
            if abs(dx) > 2 { facing = dx >= 0 ? 1 : -1 }
            if dist <= 6 {
                jumpHeight = 0
                enter(.idle)
                break
            }
            let speedFactor = min(1.0, max(0.22, dist / (70.0 * scale)))
            let desiredSpeed = 135 * energy * speedFactor
            let desiredVx = (dx / dist) * desiredSpeed
            let desiredVy = (dy / dist) * desiredSpeed
            let steerBlend = 1 - exp(-dt * 8.0)
            velocity.x += (desiredVx - velocity.x) * steerBlend
            velocity.y += (desiredVy - velocity.y) * steerBlend
            let stepMag = hypot(velocity.x, velocity.y) * dt
            if stepMag > dist {
                position = target
            } else {
                position.x += velocity.x * dt
                position.y += velocity.y * dt
            }
            stridePhase += dt * (4.5 + 3.5 * speedFactor)
            jumpHeight = pow(sin(stridePhase), 2) * 6 * scale * speedFactor
            targetPitch = 0.06 * cos(stridePhase) * speedFactor
            idleSinceClick += dt

        case .idle:
            slide(dt: dt, friction: 8, scale: scale)
            jumpHeight = 0
            flipAngle = 0
            idleSinceClick += dt
            if !lures.isEmpty {
                enter(.alert)
            } else if idleSinceClick >= sleepThreshold {
                enter(.sleeping)
            } else if activityTime >= wanderInterval && idleSinceClick < sleepThreshold - 3.0 {
                wanderCounter += 1
                let angle = wanderAngleOffset + Double(wanderCounter) * wanderAngleStep
                let raw = CGPoint(
                    x: position.x + cos(angle) * min(bounds.width * 0.25, 280),
                    y: position.y + sin(angle) * min(bounds.height * 0.18, 140)
                )
                wanderTarget = clampToSafeArea(raw)
                enter(.wandering)
            }

        case .sleeping:
            velocity = .zero
            jumpHeight = 0
            flipAngle = 0
            sleepZAccumulator += dt
            if sleepZAccumulator >= 1.5 {
                sleepZAccumulator = 0
                spawnParticle(
                    at: CGPoint(x: position.x + 18 * scale * facing, y: position.y - 26 * scale),
                    vx: 10 * facing, vy: -26, duration: 1.8, size: 14 * scale, kind: .zzz
                )
            }
            if !lures.isEmpty {
                enter(.waking)
            }
        }

        advanceSquashSpring(target: squashTarget, gait: gaitSquash, dt: dt)
        bodyPitch += (targetPitch - bodyPitch) * (1 - exp(-dt * 12))
        updateTailSpine(dt: dt, scale: scale)

        // Emit spirit trail ribbon from the tail tip during high-energy motion
        switch activity {
        case .running, .pouncing, .flipping, .zoomies:
            trailAccumulator += dt
            if trailAccumulator >= 0.025, let tip = tailSpine.last {
                trailAccumulator = 0
                trail.append(TrailPoint(position: tip))
                if trail.count > 28 { trail.removeFirst(trail.count - 28) }
            }
        default:
            trailAccumulator = 0
        }

        pruneLists()
    }

    /// Launch speed and airtime of a leap reaching `apex` points (at scale 1) under `leapGravity`.
    static func leap(apex: Double, scale: Double) -> (duration: Double, launchSpeed: Double) {
        let gravity = leapGravity * scale
        let launch = (2.0 * gravity * apex * scale).squareRoot()
        return (2.0 * launch / gravity, launch)
    }

    /// Height of a leap `t` seconds after takeoff: `v0·t − g·t²/2`, never below the ground.
    static func leapHeight(at t: Double, leap: (duration: Double, launchSpeed: Double), scale: Double) -> Double {
        max(0, leap.launchSpeed * t - 0.5 * leapGravity * scale * t * t)
    }

    /// Touchdown: vertical impact speed kicks the squash spring, so harder landings compress more.
    private mutating func land(impactSpeed: Double, scale: Double) {
        squashVelocity += min(6.0, impactSpeed / (150.0 * scale))
    }

    /// Under-damped mass-spring body squash (about 2.7 Hz) with a rhythmic gait term layered on top.
    private mutating func advanceSquashSpring(target: Double, gait: Double, dt: Double) {
        let omega = 17.0
        let zeta = 0.32
        let steps = max(1, Int((dt * 240).rounded(.up)))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            let accel = omega * omega * (target - squashDeflection) - 2.0 * zeta * omega * squashVelocity
            squashVelocity += accel * h
            squashDeflection += squashVelocity * h
        }
        if squashDeflection > 0.30 || squashDeflection < -0.22 {
            squashDeflection = min(0.30, max(-0.22, squashDeflection))
            squashVelocity = 0
        }
        let total = min(0.34, max(-0.26, squashDeflection + gait))
        squashY = 1.0 - total
        // Roughly volume preserving: what is lost in height bulges out sideways
        squashX = 1.0 + total * 0.85
    }

    /// Coasts on leftover momentum under exponential ground friction, stopping at the safe-area walls.
    private mutating func slide(dt: Double, friction: Double, scale: Double) {
        let speed = hypot(velocity.x, velocity.y)
        guard speed > 1.5 else {
            velocity = .zero
            return
        }
        let decay = exp(-friction * dt)
        // Exact distance covered while decaying, so the skid length does not depend on frame rate
        let travel = (1.0 - decay) / friction
        let raw = CGPoint(x: position.x + velocity.x * travel, y: position.y + velocity.y * travel)
        let clamped = clampToSafeArea(raw)
        velocity.x = abs(clamped.x - raw.x) > 0.001 ? 0 : velocity.x * decay
        velocity.y = abs(clamped.y - raw.y) > 0.001 ? 0 : velocity.y * decay
        position = clamped

        if speed > 110 * scale {
            dustAccumulator += dt
            if dustAccumulator >= 0.06 {
                dustAccumulator = 0
                spawnParticle(
                    at: CGPoint(x: position.x - facing * 10 * scale, y: position.y + 18 * scale),
                    vx: -velocity.x * 0.15, vy: -18, duration: 0.40, size: 9 * scale, kind: .dust
                )
            }
        }
    }

    private mutating func enter(_ next: Activity) {
        activity = next
        activityTime = 0
        if next == .zoomies { zoomDirection = facing }
        if next == .flipping { flipDirection = facing }
        if next != .pouncing && next != .flipping { flipAngle = 0 }
        if next != .sleeping { sleepZAccumulator = 0 }
        dustAccumulator = 0
    }

    private mutating func updateTailSpine(dt: Double, scale: Double) {
        let n = Self.tailJointCount
        if tailSpine.count != n {
            tailSpine = Self.defaultTailSpine(from: position, facing: facingSmooth, scale: scale)
            tailVelocity = []
        }
        if tailVelocity.count != n {
            tailVelocity = Array(repeating: .zero, count: n)
        }
        let segLen = 9.5 * scale

        if activity == .sleeping {
            // Curl the segmented tail gracefully around the loafing fox toward the front nose
            let hip = CGPoint(x: position.x - 24 * facing * scale, y: position.y + 8 * scale)
            tailSpine[0] = hip
            for j in 1..<n {
                let t = Double(j) / Double(n - 1)
                let arcAngle = .pi * 0.92 - t * 2.35
                let sway = sin(tailPhase + t * 2.0) * 1.8 * scale
                let desired = CGPoint(
                    x: position.x + cos(arcAngle) * (32 + t * 8) * scale * (-facing),
                    y: position.y + (16 + sin(arcAngle) * 14) * scale + sway
                )
                let cur = tailSpine[j]
                tailSpine[j] = CGPoint(
                    x: cur.x + (desired.x - cur.x) * min(1, dt * 7),
                    y: cur.y + (desired.y - cur.y) * min(1, dt * 7)
                )
                tailVelocity[j] = .zero
            }
            tailCurled = true
            return
        }

        let isMobile = activity == .running || activity == .pouncing || activity == .flipping || activity == .zoomies || activity == .wandering
        let hx = -21 * facingSmooth * scale
        let hy = (isMobile ? 3.0 : 6.0) * scale
        let newRoot: CGPoint
        if abs(flipAngle) > 0.001 {
            let cosF = cos(flipAngle)
            let sinF = sin(flipAngle)
            let rx = hx * cosF - hy * sinF
            let ry = hx * sinF + hy * cosF
            newRoot = CGPoint(x: position.x + rx, y: position.y - jumpHeight + ry)
        } else {
            newRoot = CGPoint(x: position.x + hx, y: position.y - jumpHeight + hy)
        }

        var oldRoot = tailSpine[0]
        let wakingFromCurl = tailCurled
        // A teleport (resize, wake from the sleep curl) carries the tail along instead of whipping it
        if tailCurled || hypot(newRoot.x - oldRoot.x, newRoot.y - oldRoot.y) > segLen * 6 {
            let shiftX = newRoot.x - oldRoot.x
            let shiftY = newRoot.y - oldRoot.y
            for j in 0..<n {
                tailSpine[j].x += shiftX
                tailSpine[j].y += shiftY
                tailVelocity[j] = .zero
            }
            oldRoot = newRoot
        }

        let dirX = -facingSmooth
        let liftY = isMobile ? -0.18 : -0.45
        let restX = dirX * (isMobile ? 0.90 : 0.92)
        let restY = isMobile ? liftY * 0.45 : liftY
        let wagAmp = activity == .petted || activity == .celebrating ? 0.30 : 0.14
        // Thick root is stiff, the fluffy tip is loose and lags; light damping lets the plume overshoot
        let rootOmega = isMobile ? 15.0 : 24.0
        let damping = isMobile ? 4.5 : 7.5
        let maxJointSpeed = 3200.0 * scale

        let substeps = max(1, Int((dt * 180).rounded(.up)))
        let h = dt / Double(substeps)
        let dampingFactor = exp(-damping * h)
        for s in 1...substeps {
            let u = Double(s) / Double(substeps)
            tailSpine[0] = CGPoint(x: oldRoot.x + (newRoot.x - oldRoot.x) * u,
                                   y: oldRoot.y + (newRoot.y - oldRoot.y) * u)
            for j in 1..<n {
                let frac = Double(j) / Double(n - 1)
                let parent = tailSpine[j - 1]
                // Rest direction swung by the wag (seated) or the travelling whip (on the move)
                let swing = isMobile
                    ? sin(tailPhase - frac * 2.8) * 0.30 * frac
                    : sin(tailPhase - frac * 2.4) * wagAmp
                let cosS = cos(swing)
                let sinS = sin(swing)
                var rx = restX * cosS - restY * sinS
                var ry = restX * sinS + restY * cosS
                let rl = max(0.0001, hypot(rx, ry))
                rx /= rl
                ry /= rl
                let target = CGPoint(x: parent.x + rx * segLen, y: parent.y + ry * segLen)

                let omega = rootOmega * (1.0 - 0.4 * frac)
                let old = tailSpine[j]
                var v = tailVelocity[j]
                v.x = (v.x + omega * omega * (target.x - old.x) * h) * dampingFactor
                v.y = (v.y + omega * omega * (target.y - old.y) * h) * dampingFactor
                var next = CGPoint(x: old.x + v.x * h, y: old.y + v.y * h)

                // Inextensible segment: project back onto the circle around the parent joint
                var ddx = next.x - parent.x
                var ddy = next.y - parent.y
                let d = hypot(ddx, ddy)
                if d < 0.0001 {
                    ddx = rx
                    ddy = ry
                } else {
                    ddx /= d
                    ddy /= d
                }
                next = CGPoint(x: parent.x + ddx * segLen, y: parent.y + ddy * segLen)

                // Velocity includes the constraint correction (position-based dynamics), capped for safety
                var nv = CGPoint(x: (next.x - old.x) / h, y: (next.y - old.y) / h)
                let speed = hypot(nv.x, nv.y)
                if speed > maxJointSpeed {
                    nv.x *= maxJointSpeed / speed
                    nv.y *= maxJointSpeed / speed
                }
                tailVelocity[j] = nv
                tailSpine[j] = next
            }
        }
        if wakingFromCurl {
            // The curl is not length-consistent, so the first projection above moved joints a long
            // way in one substep; start the awake chain from rest instead of from that jolt
            for j in 0..<n { tailVelocity[j] = .zero }
        }
        tailCurled = false
    }

    private mutating func advanceEffects(dt: Double) {
        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in trail.indices { trail[i].age += dt }
        trail.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            switch particles[i].kind {
            case .heart, .zzz, .alert:
                particles[i].velocity.y *= (1.0 - 0.5 * dt)
            case .dust:
                particles[i].velocity.x *= (1.0 - 2.2 * dt)
                particles[i].velocity.y *= (1.0 - 2.2 * dt)
            case .star, .sparkle, .droplet, .bubble, .petal, .glow, .ember:
                particles[i].velocity.y += 45 * dt
                particles[i].velocity.x *= (1.0 - 1.5 * dt)
            }
        }
        particles.removeAll { $0.age >= $0.duration }
    }

    private mutating func spawnParticle(at pos: CGPoint, vx: Double, vy: Double,
                                        duration: Double, size: Double, kind: CompanionParticle.Kind) {
        particles.append(CompanionParticle(
            position: pos, velocity: CGPoint(x: vx, y: vy),
            age: 0, duration: duration, size: size, kind: kind
        ))
    }

    private mutating func spawnBurst(at center: CGPoint, count: Int, kind: CompanionParticle.Kind,
                                     speed: Double, size: Double) {
        for i in 0..<count {
            let angle = (Double(i) / Double(max(1, count))) * 2.0 * .pi + Double(i) * 0.37
            let mag = speed * (0.65 + 0.35 * Double((i * 7) % 5) / 4.0)
            spawnParticle(
                at: center,
                vx: cos(angle) * mag,
                vy: sin(angle) * mag - 24,
                duration: 0.72,
                size: size,
                kind: kind
            )
        }
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        let minX = min(70.0, bounds.width * 0.15)
        let maxX = max(minX, bounds.width - minX)
        let minY = min(90.0, bounds.height * 0.18)
        let maxY = max(minY, bounds.height - 90.0)
        return CGPoint(
            x: min(maxX, max(minX, point.x)),
            y: min(maxY, max(minY, point.y))
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 12 { ripples.removeFirst(ripples.count - 12) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}

/// Click-interactive Koi Pond school simulation in display-local top-left coordinates (#17).
public struct KoiCompanion: Equatable, Sendable {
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
    public let swimPattern: SwimPattern
    public let orbitDirection: Double
    public private(set) var fish: [Fish]
    public private(set) var pellets: [Pellet]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe
        if monitorIndex == 0 && seed == 0 {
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
            var variants = trios[slot % trios.count]
            if slot >= 3 {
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
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        for i in fish.indices {
            let old = fish[i].position
            fish[i].position.x = min(safe.width - 50, max(50, fish[i].position.x))
            fish[i].position.y = min(safe.height - 60, max(60, fish[i].position.y))
            let dx = fish[i].position.x - old.x
            let dy = fish[i].position.y - old.y
            if abs(dx) > 0.001 || abs(dy) > 0.001 {
                for j in fish[i].spine.indices {
                    fish[i].spine[j].x += dx
                    fish[i].spine[j].y += dy
                }
                for j in fish[i].centerline.indices {
                    fish[i].centerline[j].x += dx
                    fish[i].centerline[j].y += dy
                }
            }
        }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        let scale = FoxCompanion.scaleFactor(for: settings.size)
        ripples.append(CompanionRipple(center: point, duration: 0.95, maxRadius: 95 * scale, tint: .water))

        // Check if user clicked on any koi -> startle splash & dart!
        let hitRadius = 46 * scale
        var splashedAny = false
        for i in fish.indices {
            let head = fish[i].position
            let mid = fish[i].spine.count > 3 ? fish[i].spine[3] : head
            if hypot(point.x - head.x, point.y - head.y) <= hitRadius
                || hypot(point.x - mid.x, point.y - mid.y) <= hitRadius {
                fish[i].splashTimer = 0.75
                // C-start escape: a yaw impulse whips the body into a C, then the tail kicks it away
                let away = atan2(fish[i].position.y - point.y, fish[i].position.x - point.x)
                var turn = atan2(sin(away - fish[i].angle), cos(away - fish[i].angle))
                if abs(turn) < 0.35 { turn = (i % 2 == 0 ? 0.85 : -0.85) }
                fish[i].escapeHeading = fish[i].angle + turn
                fish[i].cStartSide = turn >= 0 ? 1 : -1
                fish[i].cStartTimer = 0.22
                fish[i].angularVelocity = fish[i].cStartSide * min(9.0, 3.5 + abs(turn) * 3.2)
                fish[i].tailBeat = 1.6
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

    public mutating func step(dt rawDt: Double, settings: InteractiveWallpaper) {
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

        let snapshotFish = fish
        let marginX = min(75.0, bounds.width * 0.14)
        let marginY = min(85.0, bounds.height * 0.16)
        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        let minDim = min(bounds.width, bounds.height)
        // Heading-target gain (1/s): a pattern's turn-rate wish becomes an angle `rate / gain` ahead
        let headingGain = 2.6

        var meanShoalAngle = 0.0
        if swimPattern == .shoaling && !snapshotFish.isEmpty {
            let sumCos = snapshotFish.reduce(0.0) { $0 + cos($1.angle) }
            let sumSin = snapshotFish.reduce(0.0) { $0 + sin($1.angle) }
            meanShoalAngle = atan2(sumSin, sumCos)
        }

        for i in fish.indices {
            fish[i].wanderPhase += dt
            fish[i].wakeTimer += dt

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
                switch swimPattern {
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
                    let tangentAngle = radialAngle + orbitDirection * (.pi * 0.5)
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
                    let schoolCurve = sin(snapshotFish[0].wanderPhase * 0.34) * 0.65 + fish[i].turnBias * 0.45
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

            // Smooth boundary steering back into pond
            let pos = fish[i].position
            if pos.x < marginX || pos.x > bounds.width - marginX
                || pos.y < marginY || pos.y > bounds.height - marginY {
                let centerAngle = atan2(bounds.height * 0.5 - pos.y, bounds.width * 0.5 - pos.x)
                desiredAngle = CompanionMath.blendAngle(desiredAngle, centerAngle, weight: 0.8)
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

            fish[i].position.x += fish[i].velocity.x * dt
            fish[i].position.y += fish[i].velocity.y * dt
            // Pond walls stop motion into them rather than letting it pile up
            if fish[i].position.x < 20 || fish[i].position.x > bounds.width - 20 {
                fish[i].position.x = min(max(20, fish[i].position.x), bounds.width - 20)
                fish[i].velocity.x = 0
            }
            if fish[i].position.y < 20 || fish[i].position.y > bounds.height - 20 {
                fish[i].position.y = min(max(20, fish[i].position.y), bounds.height - 20)
                fish[i].velocity.y = 0
            }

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
        for i in fish.indices { updateSpine(of: i, scale: scale) }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            if particles[i].kind == .droplet { particles[i].velocity.y += 95 * dt }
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
            for b in (a + 1)..<fish.count {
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
                    if closing < 0 {
                        fish[a].velocity.x -= nx * closing * 0.5
                        fish[a].velocity.y -= ny * closing * 0.5
                        fish[b].velocity.x += nx * closing * 0.5
                        fish[b].velocity.y += ny * closing * 0.5
                    }
                }
            }
        }
        for i in fish.indices {
            fish[i].position.x = min(max(20, fish[i].position.x), bounds.width - 20)
            fish[i].position.y = min(max(20, fish[i].position.y), bounds.height - 20)
        }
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
