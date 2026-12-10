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
}
