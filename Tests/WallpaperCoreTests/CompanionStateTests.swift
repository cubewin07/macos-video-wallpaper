import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct CompanionStateTests {
    @Test func foxChasesLurePouncesAndCelebrates() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1200, height: 800))
        let start = fox.position

        // Click far right of fox -> alert -> run -> pounce -> celebrate
        let lurePoint = CGPoint(x: start.x + 280, y: start.y - 30)
        fox.handleClick(at: lurePoint, settings: settings)
        #expect(fox.activity == .alert)
        #expect(fox.lures.count == 1)
        #expect(fox.facing == 1)

        var seenRunning = false
        var seenPouncing = false
        var seenCelebrating = false
        for _ in 0..<80 {
            fox.step(dt: 0.03, settings: settings)
            if fox.activity == .running { seenRunning = true }
            if fox.activity == .pouncing { seenPouncing = true }
            if fox.activity == .celebrating { seenCelebrating = true }
        }
        #expect(seenRunning)
        #expect(seenPouncing)
        #expect(seenCelebrating)
        #expect(fox.lures.isEmpty)
        #expect(hypot(fox.position.x - lurePoint.x, fox.position.y - lurePoint.y) < 30)
    }

    @Test func foxPettingAndDoubleClickBackflip() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1200, height: 800))

        // Single click directly on fox -> petted + heart particles
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .petted)
        #expect(fox.particles.contains { $0.kind == .heart })

        // Rapid second click -> acrobatic flip + stars
        fox.step(dt: 0.05, settings: settings)
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .flipping)
        #expect(fox.particles.contains { $0.kind == .star })

        var peakJump = 0.0
        var maxFlipAngle = 0.0
        for _ in 0..<25 {
            fox.step(dt: 0.04, settings: settings)
            peakJump = max(peakJump, fox.jumpHeight)
            maxFlipAngle = max(maxFlipAngle, abs(fox.flipAngle))
        }
        #expect(peakJump > 70)
        #expect(maxFlipAngle > .pi)
        #expect(fox.activity == .idle)
        #expect(fox.flipAngle == 0)
    }

    @Test func foxSleepsAfterInactivityAndWakesForClick() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 0.8, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1200, height: 800))

        for _ in 0..<400 {
            fox.step(dt: 0.05, settings: settings)
        }
        #expect(fox.activity == .sleeping)
        #expect(fox.particles.contains { $0.kind == .zzz })

        let target = CGPoint(x: 200, y: 200)
        fox.handleClick(at: target, settings: settings)
        #expect(fox.activity == .waking)
        #expect(fox.lures.count == 1)

        var chasedAfterWaking = false
        for _ in 0..<40 {
            fox.step(dt: 0.03, settings: settings)
            if fox.activity == .running { chasedAfterWaking = true }
        }
        #expect(chasedAfterWaking)
    }

    @Test func koiChasesTreatsSplashesOnClickAndKeepsValidSpine() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 1200, height: 800))
        #expect(koi.fish.count == 3)
        #expect(koi.fish.allSatisfy { $0.spine.count == KoiCompanion.Fish.jointCount })

        // Click empty water -> drops 3 treats
        let emptyWater = CGPoint(x: 150, y: 150)
        koi.handleClick(at: emptyWater, settings: settings)
        #expect(koi.pellets.count == 3)

        // Advance simulation until treats are eaten
        for _ in 0..<200 {
            koi.step(dt: 0.04, settings: settings)
        }
        #expect(koi.pellets.count < 3)

        // Click directly on first fish -> startle splash & droplets
        let fishHead = koi.fish[0].position
        koi.handleClick(at: fishHead, settings: settings)
        #expect(koi.fish[0].splashTimer > 0)
        #expect(koi.particles.contains { $0.kind == .droplet || $0.kind == .bubble })

        // Verify spine lengths remain bounded and finite after movement
        for _ in 0..<50 { koi.step(dt: 0.04, settings: settings) }
        for f in koi.fish {
            let expectedSeg = f.length / Double(KoiCompanion.Fish.jointCount - 1)
            for idx in 1..<f.spine.count {
                let d = hypot(f.spine[idx].x - f.spine[idx - 1].x, f.spine[idx].y - f.spine[idx - 1].y)
                #expect(abs(d - expectedSeg) < 0.01)
                #expect(d.isFinite)
            }
        }
    }

    @Test func foxTailSpineTrailsSmoothlyAndChainsMultipleLures() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        #expect(fox.tailSpine.count == FoxCompanion.tailJointCount)

        let lureA = CGPoint(x: 980, y: 360)
        let lureB = CGPoint(x: 340, y: 520)
        fox.handleClick(at: lureA, settings: settings)
        fox.handleClick(at: lureB, settings: settings)
        #expect(fox.lures.count == 2)

        var sawTrail = false
        for _ in 0..<180 {
            fox.step(dt: 0.03, settings: settings)
            if !fox.trail.isEmpty { sawTrail = true }
            for idx in 1..<fox.tailSpine.count {
                let d = hypot(fox.tailSpine[idx].x - fox.tailSpine[idx - 1].x,
                              fox.tailSpine[idx].y - fox.tailSpine[idx - 1].y)
                #expect(abs(d - 9.5) < 0.05)
                #expect(d.isFinite)
            }
        }
        #expect(sawTrail)
        #expect(fox.lures.isEmpty)
        #expect(hypot(fox.position.x - lureB.x, fox.position.y - lureB.y) < 35)
    }

    @Test func foxPitchIsSymmetricLeftAndRightAndFacingNeverCollapses() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)

        var upRight = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        upRight.handleClick(at: CGPoint(x: upRight.position.x + 350, y: upRight.position.y - 260), settings: settings)
        for _ in 0..<18 { upRight.step(dt: 0.03, settings: settings) }
        #expect(upRight.activity == .running)

        var upLeft = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        upLeft.handleClick(at: CGPoint(x: upLeft.position.x - 350, y: upLeft.position.y - 260), settings: settings)
        for _ in 0..<18 {
            upLeft.step(dt: 0.03, settings: settings)
            #expect(abs(upLeft.facingSmooth) >= 0.55)
        }
        #expect(upLeft.activity == .running)
        // Moving upward (negative dy) tilts nose upward (negative pitch) equally regardless of left/right facing
        #expect(abs(upRight.bodyPitch - upLeft.bodyPitch) < 0.08)
    }

    @Test func foxZoomiesAndFlipTailOrbit() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1400, height: 900))

        // 1st click: pet -> 2nd click: flip
        fox.handleClick(at: fox.position, settings: settings)
        fox.step(dt: 0.05, settings: settings)
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .flipping)

        // Advance near 90-deg flip angle and verify tailSpine[0] orbits vertically away from baseline hip
        for _ in 0..<6 { fox.step(dt: 0.033, settings: settings) }
        let flippedHip = fox.tailSpine[0]
        #expect(abs(flippedHip.y - (fox.position.y - fox.jumpHeight)) > 10)

        // 3rd click mid-flip -> zoomies; drop a lure during zoomies and verify it sprints next
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .zoomies)

        var prevZoomPos = fox.position
        var maxZoomStep = 0.0
        for _ in 0..<25 {
            fox.step(dt: 0.03, settings: settings)
            let d = hypot(fox.position.x - prevZoomPos.x, fox.position.y - prevZoomPos.y)
            maxZoomStep = max(maxZoomStep, d)
            prevZoomPos = fox.position
        }
        #expect(maxZoomStep < 45)

        let distantLure = CGPoint(x: 200, y: 200)
        fox.handleClick(at: distantLure, settings: settings)
        #expect(fox.lures.count == 1)

        var transitionedToRun = false
        for _ in 0..<60 {
            fox.step(dt: 0.03, settings: settings)
            if fox.activity == .running { transitionedToRun = true }
        }
        #expect(transitionedToRun)
    }

    @Test func koiDiffersInVariantsPatternAndTrajectoryAcrossMonitors() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        let bounds = CGSize(width: 1440, height: 900)
        var koi0 = KoiCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("display-A"))
        var koi1 = KoiCompanion(bounds: bounds, monitorIndex: 1, seed: CompanionSeed.hash("display-B"))

        #expect(koi0.swimPattern != koi1.swimPattern)
        #expect(Set(koi0.fish.map(\.variant)) != Set(koi1.fish.map(\.variant)))

        for _ in 0..<150 {
            koi0.step(dt: 0.04, settings: settings)
            koi1.step(dt: 0.04, settings: settings)
        }

        let avgDist = zip(koi0.fish, koi1.fish).reduce(0.0) { acc, pair in
            acc + hypot(pair.0.position.x - pair.1.position.x, pair.0.position.y - pair.1.position.y)
        } / Double(koi0.fish.count)
        #expect(avgDist > 80)
        let anyHeadingDiff = zip(koi0.fish, koi1.fish).contains { abs($0.angle - $1.angle) > 0.1 }
        #expect(anyHeadingDiff)
    }

    @Test func foxDiffersInCoatAndAutonomousBehaviorAcrossMonitors() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        let bounds = CGSize(width: 1440, height: 900)
        var fox0 = FoxCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("display-A"))
        var fox1 = FoxCompanion(bounds: bounds, monitorIndex: 1, seed: CompanionSeed.hash("display-B"))

        #expect(fox0.coat != fox1.coat)
        #expect(fox0.facing != fox1.facing)
        #expect(fox0.position != fox1.position)

        for _ in 0..<240 {
            fox0.step(dt: 0.05, settings: settings)
            fox1.step(dt: 0.05, settings: settings)
        }

        let dist = hypot(fox0.position.x - fox1.position.x, fox0.position.y - fox1.position.y)
        #expect(dist > 40)
    }
    @Test func foxLeapsShareOneGravityAndLandingsSquashThenRebound() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        fox.handleClick(at: fox.position, settings: settings)
        fox.step(dt: 0.05, settings: settings)
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .flipping)

        // Constant gravity: the height's second difference is -g·dt² everywhere on the arc
        let dt = 1.0 / 120.0
        let flip = FoxCompanion.leap(apex: 95, scale: 1)
        var heights: [Double] = []
        var airborneTicks = 0
        while fox.activity == .flipping && airborneTicks < 400 {
            fox.step(dt: dt, settings: settings)
            heights.append(fox.jumpHeight)
            airborneTicks += 1
        }
        #expect(abs(Double(airborneTicks) * dt - flip.duration) < 2 * dt)
        #expect(abs((heights.max() ?? 0) - 95) < 1)
        for i in 2..<(heights.count - 2) where heights[i - 1] > 0 && heights[i + 1] > 0 {
            let second = heights[i + 1] - 2 * heights[i] + heights[i - 1]
            #expect(abs(second + FoxCompanion.leapGravity * dt * dt) < 0.01)
        }
        // Shorter hops fall under the same gravity, so they come down sooner
        #expect(FoxCompanion.leap(apex: 50, scale: 1).duration < flip.duration)
        #expect(abs(FoxCompanion.leap(apex: 95, scale: 1.3).duration - flip.duration) < 1e-9)

        // Touchdown compresses the body, the spring rebounds past neutral, then settles
        var minSquashY = 1.0
        var maxSquashY = 1.0
        for _ in 0..<36 {
            fox.step(dt: dt, settings: settings)
            minSquashY = min(minSquashY, fox.squashY)
        }
        for _ in 0..<60 {
            fox.step(dt: dt, settings: settings)
            maxSquashY = max(maxSquashY, fox.squashY)
        }
        for _ in 0..<160 { fox.step(dt: dt, settings: settings) }
        #expect(minSquashY < 0.90)
        #expect(maxSquashY > 1.01)
        #expect(abs(fox.squashY - 1) < 0.01)
        #expect(abs(fox.squashX - 1) < 0.01)
    }

    @Test func foxSkidsOutLeftoverMomentumIndependentOfFrameRate() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var slow = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        var fast = slow
        let start = slow.position
        slow.velocity = CGPoint(x: 320, y: -40)
        fast.velocity = slow.velocity

        var kickedUpDust = false
        for _ in 0..<60 {
            slow.step(dt: 1.0 / 60.0, settings: settings)
            kickedUpDust = kickedUpDust || slow.particles.contains { $0.kind == .dust }
        }
        for _ in 0..<120 { fast.step(dt: 1.0 / 120.0, settings: settings) }

        #expect(slow.activity == .idle)
        #expect(slow.position.x - start.x > 30)
        #expect(hypot(slow.position.x - fast.position.x, slow.position.y - fast.position.y) < 0.5)
        #expect(hypot(slow.velocity.x, slow.velocity.y) < 5)
        #expect(kickedUpDust)

        // A landing keeps only part of the leap's ground speed, so the fox stops near its catch
        var hunter = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        let lure = CGPoint(x: hunter.position.x + 300, y: hunter.position.y)
        hunter.handleClick(at: lure, settings: settings)
        var landingSpeed: Double?
        for _ in 0..<200 {
            let wasPouncing = hunter.activity == .pouncing
            hunter.step(dt: 0.02, settings: settings)
            if wasPouncing && hunter.activity == .celebrating {
                landingSpeed = hypot(hunter.velocity.x, hunter.velocity.y)
            }
        }
        #expect((landingSpeed ?? 0) > 10)
        #expect(hypot(hunter.velocity.x, hunter.velocity.y) < 2)
        #expect(hypot(hunter.position.x - lure.x, hunter.position.y - lure.y) < 20)
    }

    @Test func foxTailCarriesMomentumAndOvershootsWhenTheFoxStops() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.0, size: 320)
        var still = FoxCompanion(bounds: CGSize(width: 1400, height: 900))
        for _ in 0..<60 { still.step(dt: 1.0 / 60.0, settings: settings) }
        var moved = still

        func tipOffset(_ fox: FoxCompanion) -> Double {
            fox.tailSpine[FoxCompanion.tailJointCount - 1].x - fox.tailSpine[0].x
        }

        // Carry one fox forward (it faces right), then stop it dead
        var lagWhileMoving = 0.0
        for _ in 0..<24 {
            moved.position.x += 5
            moved.step(dt: 1.0 / 60.0, settings: settings)
            still.step(dt: 1.0 / 60.0, settings: settings)
            lagWhileMoving = min(lagWhileMoving, tipOffset(moved) - tipOffset(still))
        }
        var overshoot = 0.0
        for _ in 0..<40 {
            moved.step(dt: 1.0 / 60.0, settings: settings)
            still.step(dt: 1.0 / 60.0, settings: settings)
            overshoot = max(overshoot, tipOffset(moved) - tipOffset(still))
        }
        for _ in 0..<80 {
            moved.step(dt: 1.0 / 60.0, settings: settings)
            still.step(dt: 1.0 / 60.0, settings: settings)
        }

        #expect(moved.activity == .idle)
        #expect(lagWhileMoving < -4)
        #expect(overshoot > 2)
        #expect(abs(tipOffset(moved) - tipOffset(still)) < 1)
        for idx in 1..<moved.tailSpine.count {
            let d = hypot(moved.tailSpine[idx].x - moved.tailSpine[idx - 1].x,
                          moved.tailSpine[idx].y - moved.tailSpine[idx - 1].y)
            #expect(abs(d - 9.5) < 0.01)
        }
    }

    @Test func foxStaysFiniteUnderRapidMixedClicks() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 1.5, size: 600)
        var fox = FoxCompanion(bounds: CGSize(width: 1000, height: 700), monitorIndex: 2, seed: 9)
        var rng = CompanionRNG(seed: 5, monitorIndex: 0)
        for tick in 0..<1500 {
            if tick % 7 == 0 {
                let onFox = rng.nextBool()
                let point = onFox ? fox.position
                    : CGPoint(x: rng.nextDouble(in: 0...1000), y: rng.nextDouble(in: 0...700))
                fox.handleClick(at: point, settings: settings)
            }
            fox.step(dt: rng.nextDouble(in: 0.004...0.06), settings: settings)
            #expect(fox.position.x.isFinite && fox.position.y.isFinite)
            #expect(fox.squashX > 0.6 && fox.squashX < 1.4)
            #expect(fox.squashY > 0.6 && fox.squashY < 1.4)
            #expect(fox.tailSpine.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        }
    }
    @Test func koiUndulationAndGlideMatchAcrossFrameRates() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var slow = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        var fast = slow
        for _ in 0..<150 { slow.step(dt: 1.0 / 60.0, settings: settings) }
        for _ in 0..<300 { fast.step(dt: 1.0 / 120.0, settings: settings) }
        for (a, b) in zip(slow.fish, fast.fish) {
            #expect(hypot(a.position.x - b.position.x, a.position.y - b.position.y) < 6)
            let tipA = a.spine[KoiCompanion.Fish.jointCount - 1]
            let tipB = b.spine[KoiCompanion.Fish.jointCount - 1]
            #expect(hypot(tipA.x - tipB.x, tipA.y - tipB.y) < 8)
        }
    }

    @Test func koiCruiseInBurstAndCoastStrokes() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        for _ in 0..<120 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        var minSpeed = Double.greatestFiniteMagnitude
        var maxSpeed = 0.0
        var minBeat = Double.greatestFiniteMagnitude
        var maxBeat = 0.0
        var maxSlip = 0.0
        for _ in 0..<360 {
            koi.step(dt: 1.0 / 60.0, settings: settings)
            let f = koi.fish[0]
            minSpeed = min(minSpeed, f.speed)
            maxSpeed = max(maxSpeed, f.speed)
            minBeat = min(minBeat, f.tailBeat)
            maxBeat = max(maxBeat, f.tailBeat)
            let slip = abs(-f.velocity.x * sin(f.angle) + f.velocity.y * cos(f.angle))
            maxSlip = max(maxSlip, slip / max(1, f.speed))
        }
        // Speed swells in each burst and bleeds off in the glide; the tail beat follows the thrust
        #expect(minSpeed < maxSpeed * 0.85)
        #expect(minSpeed > 30)
        #expect(minBeat < 0.35)
        #expect(maxBeat > 0.8)
        // Lateral drag keeps the body nearly aligned with its motion even through turns
        #expect(maxSlip < 0.35)
    }

    @Test func koiCStartSpinsAwayFromPokeWithoutSnapping() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        for _ in 0..<30 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        let f = koi.fish[0]
        // Poke just ahead of the nose: the escape heading points back over its own body
        let poke = CGPoint(x: f.position.x + cos(f.angle) * 18, y: f.position.y + sin(f.angle) * 18)
        let away = atan2(f.position.y - poke.y, f.position.x - poke.x)
        koi.handleClick(at: poke, settings: settings)
        #expect(koi.fish[0].splashTimer > 0)
        #expect(abs(koi.fish[0].angle - f.angle) < 1e-9)

        var prevAngle = koi.fish[0].angle
        var maxFrameTurn = 0.0
        var maxCoil = 0.0
        for _ in 0..<45 {
            koi.step(dt: 1.0 / 60.0, settings: settings)
            let g = koi.fish[0]
            maxFrameTurn = max(maxFrameTurn, abs(atan2(sin(g.angle - prevAngle), cos(g.angle - prevAngle))))
            prevAngle = g.angle
            // Tail tip displacement off the head's axis shows the C-shaped coil
            let tip = g.spine[KoiCompanion.Fish.jointCount - 1]
            let rel = CGPoint(x: tip.x - g.position.x, y: tip.y - g.position.y)
            maxCoil = max(maxCoil, abs(-rel.x * sin(g.angle) + rel.y * cos(g.angle)))
        }
        let g = koi.fish[0]
        #expect(maxFrameTurn < 0.2)
        #expect(maxCoil > g.length * 0.25)
        #expect(abs(atan2(sin(g.angle - away), cos(g.angle - away))) < 0.9)
        #expect(hypot(g.position.x - poke.x, g.position.y - poke.y) > 80)
        for idx in 1..<g.spine.count {
            let d = hypot(g.spine[idx].x - g.spine[idx - 1].x, g.spine[idx].y - g.spine[idx - 1].y)
            #expect(abs(d - g.length / Double(KoiCompanion.Fish.jointCount - 1)) < 0.01)
        }
    }

    @Test func koiBrakeToTurnForFoodBehindAndSuckItIn() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        for _ in 0..<30 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        let f = koi.fish[1]
        let behind = CGPoint(x: min(1300, max(140, f.position.x - cos(f.angle) * 170)),
                             y: min(760, max(140, f.position.y - sin(f.angle) * 170)))
        koi.handleClick(at: behind, settings: settings)
        #expect(koi.pellets.count == 3)

        var slowestWhileTurning = Double.greatestFiniteMagnitude
        var ateAll = false
        for _ in 0..<480 {
            koi.step(dt: 1.0 / 60.0, settings: settings)
            slowestWhileTurning = min(slowestWhileTurning, koi.fish[1].speed)
            if koi.pellets.isEmpty {
                ateAll = true
                break
            }
        }
        #expect(ateAll)
        #expect(slowestWhileTurning < f.baseSpeed * 1.4)

        // A treat just ahead of a mouth is drawn toward it far faster than it drifts
        var pond = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        let fish = pond.fish[2]
        let ahead = CGPoint(x: fish.position.x + cos(fish.angle) * 62, y: fish.position.y + sin(fish.angle) * 62)
        pond.handleClick(at: ahead, settings: settings)
        #expect(pond.pellets.count == 3)
        let before = pond.pellets.map { hypot($0.position.x - fish.position.x, $0.position.y - fish.position.y) }
        pond.step(dt: 1.0 / 60.0, settings: settings)
        // Drift alone moves a treat under 0.1 pt per frame
        let pulledIn = zip(before, pond.pellets).contains { start, pellet in
            start - hypot(pellet.position.x - fish.position.x, pellet.position.y - fish.position.y) > 0.4
        }
        #expect(pulledIn)
    }

    @Test func koiBodiesDoNotPassThroughEachOther() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.5, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 900, height: 600), monitorIndex: 3, seed: 21)
        var closest = Double.greatestFiniteMagnitude
        for tick in 0..<1200 {
            if tick % 150 == 0 {
                koi.handleClick(at: CGPoint(x: 450, y: 300), settings: settings)
            }
            koi.step(dt: 1.0 / 60.0, settings: settings)
            if tick > 30 {
                for a in 0..<koi.fish.count {
                    for b in (a + 1)..<koi.fish.count {
                        let d = hypot(koi.fish[a].position.x - koi.fish[b].position.x,
                                      koi.fish[a].position.y - koi.fish[b].position.y)
                        closest = min(closest, d)
                    }
                }
            }
            #expect(koi.fish.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite && $0.speed.isFinite })
        }
        #expect(closest > 12)
    }
    @Test func foxTailWakesFromTheCurlWithoutAWhip() {
        let settings = InteractiveWallpaper(isOn: true, style: .fox, strength: 0.8, size: 320)
        var fox = FoxCompanion(bounds: CGSize(width: 1200, height: 800))
        for _ in 0..<400 { fox.step(dt: 0.05, settings: settings) }
        #expect(fox.activity == .sleeping)
        fox.handleClick(at: fox.position, settings: settings)
        #expect(fox.activity == .waking)

        // Before the hop lands, the tail should ease out of the curl rather than jolt
        fox.step(dt: 1.0 / 60.0, settings: settings)
        var prevTip = fox.tailSpine[FoxCompanion.tailJointCount - 1]
        var maxTipJump = 0.0
        for _ in 0..<8 {
            fox.step(dt: 1.0 / 60.0, settings: settings)
            let tip = fox.tailSpine[FoxCompanion.tailJointCount - 1]
            maxTipJump = max(maxTipJump, hypot(tip.x - prevTip.x, tip.y - prevTip.y))
            prevTip = tip
        }
        #expect(fox.activity == .waking)
        #expect(maxTipJump < 10)
    }

    @Test func koiBrakeHardWhenChasingFoodAboveTargetSpeed() {
        let settings = InteractiveWallpaper(isOn: true, style: .koi, strength: 1.0, size: 320)
        var koi = KoiCompanion(bounds: CGSize(width: 1440, height: 900))
        for _ in 0..<30 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        let base = koi.fish[1].baseSpeed
        // Sprint first (startle), then drop food behind it once the sprint has ended
        koi.handleClick(at: koi.fish[1].position, settings: settings)
        for _ in 0..<46 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        let g = koi.fish[1]
        #expect(g.splashTimer == 0)
        let sprintSpeed = g.speed
        #expect(sprintSpeed > base * 1.6)
        let behind = CGPoint(x: min(1300, max(140, g.position.x - cos(g.angle) * 170)),
                             y: min(760, max(140, g.position.y - sin(g.angle) * 170)))
        koi.handleClick(at: behind, settings: settings)

        // Coming about sheds some speed through lateral drag anyway; flaring the fins sheds it
        // fast enough to turn tight (coasting alone is still near 65% of the sprint here)
        for _ in 0..<24 { koi.step(dt: 1.0 / 60.0, settings: settings) }
        #expect(koi.fish[1].speed < sprintSpeed * 0.5)
    }
}
