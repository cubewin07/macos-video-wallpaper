import CoreGraphics
import Foundation

/// Click-interactive Kitsune / Spirit Fox simulation in display-local top-left coordinates (#17).
public struct FoxCompanion: Equatable, DesktopCompanion {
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
        /// Leaping or falling between ledges.
        case airborne
        /// After a toy.
        case playing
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
    /// The desk as of the last step or click.
    var world: CompanionWorld
    public var coat: Coat
    public var position: CGPoint
    public var velocity: CGPoint
    public var facing: Double
    public var facingSmooth: Double
    public var bodyPitch: Double
    public internal(set) var activity: Activity
    public private(set) var activityTime: Double
    public internal(set) var idleSinceClick: Double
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
    public internal(set) var lures: [Lure]
    public private(set) var tailSpine: [CGPoint]
    public private(set) var trail: [TrailPoint]
    public internal(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    public var hold: CompanionHold?
    /// Seconds before it minds the pointer again.
    var pointerCooldown = 0.0

    var wanderTarget: CGPoint?
    private var pounceStart: CGPoint = .zero
    private var pounceTarget: CGPoint = .zero
    private var zoomCenter: CGPoint = .zero
    private var zoomDirection: Double = 1
    private var flipDirection: Double = 1
    private var recentPetTimer: Double = 0
    var wanderCounter: Int = 0
    private var wanderInterval: Double = 7.5
    private var sleepThreshold: Double = 18.0
    var wanderAngleStep: Double = 2.39996
    var wanderAngleOffset: Double = 0
    private var dustAccumulator: Double = 0
    private var trailAccumulator: Double = 0
    private var sleepZAccumulator: Double = 0
    /// Spring-damped body compression (`+` squashes, `-` stretches) and its rate, excited by landing impacts.
    private var squashDeflection: Double = 0
    var squashVelocity: Double = 0
    /// Per-joint tail velocities (points/s) so the plume keeps momentum, overshoots, and settles.
    private var tailVelocity: [CGPoint] = []
    /// True while the tail is curled for sleep; the first awake update starts the chain from rest.
    private var tailCurled = false

    /// Gravity for every leap, in points/s² at scale 1: one constant, so apex height sets airtime.
    static let leapGravity = 2000.0

    /// The surface under the paws while windows are solid.
    var footing: CompanionLedge?
    /// Movement of that surface not yet ridden out.
    var carry = CGPoint.zero
    var caughtInAir = false
    /// Speed of a window carrying the fox, which it keeps when it comes off.
    var drift = CGPoint.zero
    /// Thrown and not yet settled: it bounces and tumbles.
    var isThrown = false
    /// Tumbling speed, radians per second.
    var spin = 0.0
    /// Seconds until it feels like playing with a toy again.
    var playCooldown = 3.0
    /// What is left of this bout of play.
    var playLeft = 0.0
    /// A moment after batting a toy, in which it watches it fly.
    var batPause = 0.0
    /// In the air after a toy.
    var isPlayLeap = false
    var bats = 0
    /// Seconds until it will be drawn back into play by a toy that only rolls against it.
    var boredLeft = 0.0
    /// The toy it played with last, by its place in the box: next time another one is nicer.
    var lastToy: Int?
    var enteredLongAgo: Bool { activityTime > 8 }

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0, variant: Int? = nil) {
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
        self.world = CompanionWorld(bounds: safe)
        self.coat = variant.map { coats[abs($0) % coats.count] } ?? selectedCoat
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

    public var creaturePositions: [CGPoint] { [position] }

    public mutating func translate(by offset: CGPoint) {
        position.shift(by: offset)
        for i in tailSpine.indices { tailSpine[i].shift(by: offset) }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        handleClick(at: point, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func step(dt: Double, settings: InteractiveWallpaper) {
        step(dt: dt, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        idleSinceClick = 0
        lookTarget = point
        let scale = Self.scaleFactor(for: settings.size)
        let hitCenter = CGPoint(x: position.x, y: position.y - 12 * scale)
        let hitRadius = 58 * scale
        let dist = hypot(point.x - hitCenter.x, point.y - hitCenter.y)

        if dist <= hitRadius {
            if activity == .airborne {
                spawnBurst(at: hitCenter, count: 4, kind: .heart, speed: 60 * scale, size: 12 * scale)
            } else if activity == .sleeping {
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
        case .pouncing, .flipping, .zoomies, .airborne:
            break
        case .idle, .alert, .celebrating, .petted, .wandering, .playing:
            enter(.alert)
            spawnParticle(at: CGPoint(x: position.x, y: position.y - 54 * scale),
                          vx: 0, vy: -28, duration: 0.65, size: 15 * scale, kind: .alert)
        }
        pruneLists()
    }

    public mutating func step(dt rawDt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        // One in the hand is moved by it even over a paused monitor, so it can be brought back
        guard hold != nil || !world.isFrozen(position) else { return }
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
        case .running, .pouncing, .flipping, .zoomies, .airborne, .playing: 9.0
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

        if world.isSolid {
            holdFooting(dt: dt, scale: scale)
        } else {
            footing = nil
        }
        noticePointer(dt: dt, scale: scale)
        noticeToys(dt: dt, scale: scale)

        switch activity {
        case .airborne:
            fly(dt: dt, scale: scale)
            // In the hand its whole body swings instead
            targetPitch = hold != nil ? 0
                : min(0.34, max(-0.34, atan2(velocity.y, max(160, abs(velocity.x))) * 0.4))
            squashTarget = -0.08
            jumpHeight = 0

        case .running where world.isSolid:
            chaseOnLedges(dt: dt, scale: scale, energy: energy)
            gaitSquash = 0.085 * sin(stridePhase * 2.0)

        case .playing:
            play(dt: dt, scale: scale, energy: energy)
            gaitSquash = 0.07 * sin(stridePhase * 2.0) * min(1, abs(velocity.x) / 200)

        case .wandering where world.isSolid:
            idleSinceClick += dt
            strollOnLedge(dt: dt, scale: scale, energy: energy)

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
            let region = world.region(of: zoomCenter)
            let rx = min(region.width * 0.20, 175 * scale)
            let ry = min(region.height * 0.14, 78 * scale)
            let targetPos = clampToSafeArea(CGPoint(
                x: zoomCenter.x + sin(theta) * rx * zoomDirection,
                y: zoomCenter.y + sin(theta * 2.0) * ry * 0.65
            ))
            let dx = targetPos.x - position.x
            let dy = targetPos.y - position.y
            velocity = CGPoint(x: dx / dt, y: dy / dt)
            if abs(dx) > 0.5 { facing = dx >= 0 ? 1 : -1 }
            if world.isSolid, let ground = footing {
                position.x = min(max(targetPos.x, ground.minX + 20), max(ground.minX + 20, ground.maxX - 20))
                velocity.y = 0
            } else {
                position = targetPos
            }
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
            } else if world.isSolid && isHidden && activityTime >= 1.5 {
                setOffOnLedges(scale: scale)
            } else if idleSinceClick >= sleepThreshold {
                enter(.sleeping)
            } else if world.isSolid && activityTime >= wanderInterval && idleSinceClick < sleepThreshold - 3.0 {
                setOffOnLedges(scale: scale)
            } else if activityTime >= wanderInterval && idleSinceClick < sleepThreshold - 3.0 {
                wanderCounter += 1
                let angle = wanderAngleOffset + Double(wanderCounter) * wanderAngleStep
                let region = world.region(of: position)
                var raw = CGPoint(
                    x: position.x + cos(angle) * min(region.width * 0.25, 280),
                    y: position.y + sin(angle) * min(region.height * 0.18, 140)
                )
                // Every other stroll takes it over to a neighbouring screen
                let neighbors = world.neighbors(of: region)
                if !neighbors.isEmpty && wanderCounter % 2 == 0 {
                    let next = neighbors[(wanderCounter / 2) % neighbors.count].frame
                    raw = CGPoint(x: next.midX + cos(angle) * next.width * 0.2,
                                  y: min(next.maxY, max(next.minY, position.y)))
                }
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
            } else if !world.toys.isEmpty && activityTime > 35 {
                // With something to play with, a nap has an end
                idleSinceClick = 0
                playCooldown = min(playCooldown, 2)
                enter(.waking)
            }
        }

        advanceSquashSpring(target: squashTarget, gait: gaitSquash, dt: dt)
        bodyPitch += (targetPitch - bodyPitch) * (1 - exp(-dt * 12))
        updateTailSpine(dt: dt, scale: scale)

        // Emit spirit trail ribbon from the tail tip during high-energy motion
        switch activity {
        case .running, .pouncing, .flipping, .zoomies, .airborne, .playing:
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
    mutating func land(impactSpeed: Double, scale: Double) {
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

    mutating func enter(_ next: Activity) {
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

        let isMobile = activity == .running || activity == .pouncing || activity == .flipping
            || activity == .zoomies || activity == .wandering || activity == .airborne || activity == .playing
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
        // Held up, the tail hangs
        let restX = dirX * (hold != nil ? 0.35 : isMobile ? 0.90 : 0.92)
        let restY = hold != nil ? 0.94 : isMobile ? liftY * 0.45 : liftY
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
            switch particles[i].kind {
            case .heart, .zzz, .alert:
                particles[i].advance(dt: dt)
                particles[i].velocity.y *= exp(-0.5 * dt)
            case .dust:
                particles[i].advance(dt: dt, drag: 2.2)
            case .star, .sparkle, .droplet, .bubble, .petal, .glow, .ember:
                particles[i].advance(dt: dt, gravity: 45)
                particles[i].velocity.x *= exp(-1.5 * dt)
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

    mutating func spawnBurst(at center: CGPoint, count: Int, kind: CompanionParticle.Kind,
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

    func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        let solid = world.isSolid
        return world.confine(point) { screen in
            // On ledges the whole height is in play, down to the floor
            .init(x: min(70, screen.width * 0.15), top: solid ? 10 : min(90, screen.height * 0.18),
                  bottom: solid ? 0 : 90)
        }
    }

    private mutating func pruneLists() {
        if ripples.count > 12 { ripples.removeFirst(ripples.count - 12) }
        if particles.count > 48 { particles.removeFirst(particles.count - 48) }
    }
}
