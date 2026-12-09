import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct NewCompanionsTests {
    @Test func jellyfishClicksPlanktonRecoilAndTentacleConstraints() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        var sim = JellyfishCompanion(bounds: CGSize(width: 1400, height: 900), monitorIndex: 0, seed: 42)
        #expect(sim.jellies.count == 3)
        #expect(sim.jellies.allSatisfy {
            $0.tentacles.count == JellyfishCompanion.Jelly.tentacleCount
                && $0.tentacles.allSatisfy { $0.count == JellyfishCompanion.Jelly.tentacleJoints }
        })

        // Click empty water -> drops Plankton
        let dropPoint = CGPoint(x: 240, y: 240)
        sim.handleClick(at: dropPoint, settings: settings)
        #expect(sim.plankton.count == 1)

        // Click directly on first jelly -> recoil + glow boost + glow/bubble particles
        let hitPos = sim.jellies[0].position
        sim.handleClick(at: hitPos, settings: settings)
        #expect(sim.jellies[0].recoilTimer > 0)
        #expect(sim.jellies[0].glowBoost == 1.0)
        #expect(sim.particles.contains { $0.kind == .glow || $0.kind == .bubble })

        // Step forward and check tentacle constraint lengths remain exact and finite
        for _ in 0..<80 {
            sim.step(dt: 0.04, settings: settings)
        }
        let scale = CompanionMath.scaleFactor(for: settings.size)
        for jelly in sim.jellies {
            let expectedSeg = JellyfishCompanion.Jelly.tentacleSegmentLength(bellRadius: jelly.bellRadius, scale: scale)
            for tentacle in jelly.tentacles {
                for j in 1..<tentacle.count {
                    let d = hypot(tentacle[j].x - tentacle[j - 1].x, tentacle[j].y - tentacle[j - 1].y)
                    #expect(abs(d - expectedSeg) < 0.02)
                    #expect(d.isFinite)
                }
            }
        }
    }

    @Test func jellyfishDiffersAcrossMonitors() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        let bounds = CGSize(width: 1440, height: 900)
        var j0 = JellyfishCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("display-0"))
        var j1 = JellyfishCompanion(bounds: bounds, monitorIndex: 1, seed: CompanionSeed.hash("display-1"))

        #expect(j0.currentPattern != j1.currentPattern)
        #expect(Set(j0.jellies.map(\.species)) != Set(j1.jellies.map(\.species)))

        for _ in 0..<140 {
            j0.step(dt: 0.04, settings: settings)
            j1.step(dt: 0.04, settings: settings)
        }

        let avgDist = zip(j0.jellies, j1.jellies).reduce(0.0) { acc, pair in
            acc + hypot(pair.0.position.x - pair.1.position.x, pair.0.position.y - pair.1.position.y)
        } / Double(j0.jellies.count)
        #expect(avgDist > 60)
    }

    @Test func jellyfishTurnsSmoothlyWithoutSnapsOrEdgeFlipping() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        var sim = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 123)
        var prevHeadings = sim.jellies.map(\.heading)
        var prevDeltas = [Double](repeating: 0, count: sim.jellies.count)
        var rapidReversals = 0

        for tick in 0..<180 {
            if tick == 20 {
                // Click directly in front of jelly 0 to trigger a recoil turn
                let target = CGPoint(
                    x: sim.jellies[0].position.x + cos(sim.jellies[0].heading) * 12,
                    y: sim.jellies[0].position.y + sin(sim.jellies[0].heading) * 12
                )
                sim.handleClick(at: target, settings: settings)
            }
            sim.step(dt: 0.03, settings: settings)
            for idx in sim.jellies.indices {
                let delta = atan2(
                    sin(sim.jellies[idx].heading - prevHeadings[idx]),
                    cos(sim.jellies[idx].heading - prevHeadings[idx])
                )
                #expect(abs(delta) <= 0.12)
                #expect(sim.jellies[idx].bellContraction >= 0 && sim.jellies[idx].bellContraction <= 1.0001)
                if tick > 25 && delta * prevDeltas[idx] < -0.0002 {
                    rapidReversals += 1
                }
                prevHeadings[idx] = sim.jellies[idx].heading
                prevDeltas[idx] = delta
            }
        }
        #expect(rapidReversals < 6)
    }

    @Test func butterfliesBloomPerchScatterAndBounds() {
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)
        var sim = ButterflyCompanion(bounds: CGSize(width: 1400, height: 900), monitorIndex: 0, seed: 77)
        #expect(sim.butterflies.count == 4)

        // Click bare desktop away from all butterflies -> blooms nectar blossom
        let candidateOffsets: [CGPoint] = [
            CGPoint(x: 160, y: 160),
            CGPoint(x: 1240, y: 160),
            CGPoint(x: 700, y: 450),
            CGPoint(x: 200, y: 740),
        ]
        let flowerPos = candidateOffsets.first { pt in
            sim.butterflies.allSatisfy { hypot(pt.x - $0.position.x, pt.y - $0.position.y) > 70 }
        } ?? CGPoint(x: 700, y: 450)
        sim.handleClick(at: flowerPos, settings: settings)
        #expect(sim.blossoms.count == 1)

        var sawPerch = false
        var prevPositions = sim.butterflies.map(\.position)
        var maxStep = 0.0
        for _ in 0..<360 {
            sim.step(dt: 0.03, settings: settings)
            for idx in sim.butterflies.indices {
                let b = sim.butterflies[idx]
                let stepDist = hypot(b.position.x - prevPositions[idx].x, b.position.y - prevPositions[idx].y)
                maxStep = max(maxStep, stepDist)
                prevPositions[idx] = b.position
                #expect(b.altitude >= 0 && b.altitude <= 1.0001)
                #expect(b.wingOpenness >= 0.10 && b.wingOpenness <= 1.0001)
                #expect(b.hindWingOpenness >= 0.10 && b.hindWingOpenness <= 1.0001)
                #expect(b.verticalBob.isFinite && abs(b.verticalBob) <= 10.0)
                #expect(b.bankAngle.isFinite && abs(b.bankAngle) <= 1.0001)
            }
            if sim.butterflies.contains(where: { $0.perchTimer > 0 }) {
                sawPerch = true
                break
            }
        }
        #expect(sawPerch)
        #expect(maxStep < 30)

        // Click directly on a butterfly -> playful scatter burst
        let bPos = sim.butterflies[1].position
        sim.handleClick(at: bPos, settings: settings)
        #expect(sim.butterflies[1].scatterTimer > 0)
        #expect(sim.particles.contains { $0.kind == .sparkle || $0.kind == .petal })

        for _ in 0..<60 {
            sim.step(dt: 0.04, settings: settings)
        }
        for b in sim.butterflies {
            #expect(b.position.x >= 0 && b.position.x <= 1400)
            #expect(b.position.y >= 0 && b.position.y <= 900)
            #expect(b.position.x.isFinite && b.position.y.isFinite)
        }
    }

    @Test func butterfliesDiffersAcrossMonitors() {
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)
        let bounds = CGSize(width: 1440, height: 900)
        var b0 = ButterflyCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("display-0"))
        var b1 = ButterflyCompanion(bounds: bounds, monitorIndex: 1, seed: CompanionSeed.hash("display-1"))

        #expect(b0.flightPattern != b1.flightPattern)
        #expect(Set(b0.butterflies.map(\.species)) != Set(b1.butterflies.map(\.species)))
        #expect(Set(b0.butterflies.map(\.species.wingShape)) != Set(b1.butterflies.map(\.species.wingShape)))

        var prevAngles = b0.butterflies.map(\.angle)
        for _ in 0..<140 {
            b0.step(dt: 0.03, settings: settings)
            b1.step(dt: 0.03, settings: settings)
            for idx in b0.butterflies.indices {
                let delta = abs(atan2(sin(b0.butterflies[idx].angle - prevAngles[idx]),
                                      cos(b0.butterflies[idx].angle - prevAngles[idx])))
                #expect(delta <= 0.085)
                #expect(b0.butterflies[idx].perchTimer == 0)
                prevAngles[idx] = b0.butterflies[idx].angle
            }
        }

        let avgDist = zip(b0.butterflies, b1.butterflies).reduce(0.0) { acc, pair in
            acc + hypot(pair.0.position.x - pair.1.position.x, pair.0.position.y - pair.1.position.y)
        } / Double(b0.butterflies.count)
        #expect(avgDist > 60)
    }

    @Test func dragonChasesPearlSurgesAndKeepsValidSpine() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        var sim = DragonCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 99)
        #expect(sim.spine.count == DragonCompanion.segmentCount)

        // Click away from dragon -> summons a Spirit Pearl
        let pearlPoint = CGPoint(x: sim.position.x + 220, y: sim.position.y - 120)
        sim.handleClick(at: pearlPoint, settings: settings)
        #expect(sim.pearls.count == 1)

        var absorbedPearl = false
        for _ in 0..<120 {
            sim.step(dt: 0.03, settings: settings)
            if sim.pearls.isEmpty {
                absorbedPearl = true
                break
            }
        }
        #expect(absorbedPearl)
        #expect(!sim.trail.isEmpty)

        // Click directly on dragon head -> surge flourish + star/ember particles
        sim.handleClick(at: sim.position, settings: settings)
        #expect(sim.surgeTimer > 0)
        #expect(sim.particles.contains { $0.kind == .star || $0.kind == .ember })

        for _ in 0..<60 {
            sim.step(dt: 0.03, settings: settings)
            for idx in 2..<sim.spine.count {
                let a = atan2(sim.spine[idx - 1].y - sim.spine[idx - 2].y,
                              sim.spine[idx - 1].x - sim.spine[idx - 2].x)
                let b = atan2(sim.spine[idx].y - sim.spine[idx - 1].y,
                              sim.spine[idx].x - sim.spine[idx - 1].x)
                let bend = abs(atan2(sin(b - a), cos(b - a)))
                #expect(bend <= 0.40)
            }
        }
        let scale = CompanionMath.scaleFactor(for: settings.size)
        let expectedSeg = sim.segmentSpacing * scale
        for idx in 1..<sim.spine.count {
            let d = hypot(sim.spine[idx].x - sim.spine[idx - 1].x, sim.spine[idx].y - sim.spine[idx - 1].y)
            #expect(abs(d - expectedSeg) < 0.05)
            #expect(d.isFinite)
        }
    }

    @Test func dragonDiffersAcrossMonitors() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        let bounds = CGSize(width: 1440, height: 900)
        var d0 = DragonCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("display-0"))
        var d1 = DragonCompanion(bounds: bounds, monitorIndex: 1, seed: CompanionSeed.hash("display-1"))

        #expect(d0.element != d1.element)
        #expect(d0.skyPattern != d1.skyPattern)

        for _ in 0..<140 {
            d0.step(dt: 0.04, settings: settings)
            d1.step(dt: 0.04, settings: settings)
        }

        let dist = hypot(d0.position.x - d1.position.x, d0.position.y - d1.position.y)
        #expect(dist > 80)
    }
}
