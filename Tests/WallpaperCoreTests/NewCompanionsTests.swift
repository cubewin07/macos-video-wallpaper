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

    @Test func singleBlossomClaimsOnlyOneButterflyAndPerchLifecycleIsSmooth() {
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)
        var sim = ButterflyCompanion(bounds: CGSize(width: 1400, height: 900), monitorIndex: 0, seed: 77)
        let scale = CompanionMath.scaleFactor(for: settings.size)

        // 1) Drop a single blossom away from all 4 butterflies
        let candidates: [CGPoint] = [
            CGPoint(x: 700, y: 450),
            CGPoint(x: 340, y: 320),
            CGPoint(x: 1050, y: 580),
        ]
        let flowerPos = candidates.first { pt in
            sim.butterflies.allSatisfy { hypot(pt.x - $0.position.x, pt.y - $0.position.y) > 70 }
        } ?? CGPoint(x: 700, y: 450)
        sim.handleClick(at: flowerPos, settings: settings)
        #expect(sim.blossoms.count == 1)
        let blossomID = sim.blossoms[0].id

        var firstPercherIdx: Int?
        var completedFirstPerch = false
        var ticksSinceTakeoff = 0
        var maxRecoilObserved = 0.0
        var observedActivities: Set<ButterflyCompanion.Butterfly.PerchActivity> = []
        var minWingOpennessPerched = Double.greatestFiniteMagnitude
        var maxWingOpennessPerched = 0.0
        var minAnglePerched = Double.greatestFiniteMagnitude
        var maxAnglePerched = -Double.greatestFiniteMagnitude
        var minDistPerched = Double.greatestFiniteMagnitude
        var maxDistPerched = 0.0
        var maxTiltWhileSipping = 0.0
        var maxPostTakeoffAlt = 0.0
        var postTakeoffDist = 0.0

        for _ in 0..<480 {
            sim.step(dt: 0.03, settings: settings)

            // Strict 1-flower-1-butterfly invariant on every tick
            let claimers = sim.butterflies.filter { $0.claimedBlossomID == blossomID }
            let perchers = sim.butterflies.filter { $0.perchBlossomID == blossomID }
            #expect(claimers.count <= 1)
            #expect(perchers.count <= 1)

            if let blossom = sim.blossoms.first(where: { $0.id == blossomID }) {
                maxRecoilObserved = max(maxRecoilObserved, abs(blossom.recoil))
            }

            if firstPercherIdx == nil, let idx = sim.butterflies.firstIndex(where: { $0.perchBlossomID == blossomID }) {
                firstPercherIdx = idx
            }

            if let pIdx = firstPercherIdx, !completedFirstPerch {
                let b = sim.butterflies[pIdx]
                if b.perchTimer > 0 && b.perchBlossomID == blossomID {
                    observedActivities.insert(b.perchActivity)
                    minWingOpennessPerched = min(minWingOpennessPerched, b.wingOpenness)
                    maxWingOpennessPerched = max(maxWingOpennessPerched, b.wingOpenness)
                    minAnglePerched = min(minAnglePerched, b.angle)
                    maxAnglePerched = max(maxAnglePerched, b.angle)
                    let radialDist = hypot(b.position.x - flowerPos.x, b.position.y - flowerPos.y)
                    minDistPerched = min(minDistPerched, radialDist)
                    maxDistPerched = max(maxDistPerched, radialDist)
                    if b.perchActivity == .sipping {
                        maxTiltWhileSipping = max(maxTiltWhileSipping, abs(b.perchTilt))
                    }

                    // Siblings never perch on this occupied flower and remain airborne
                    for j in sim.butterflies.indices where j != pIdx {
                        #expect(sim.butterflies[j].perchBlossomID != blossomID)
                        #expect(sim.butterflies[j].claimedBlossomID != blossomID)
                        #expect(sim.butterflies[j].altitude > 0.15)
                    }
                } else {
                    completedFirstPerch = true
                }
            } else if let pIdx = firstPercherIdx, completedFirstPerch && ticksSinceTakeoff < 30 {
                ticksSinceTakeoff += 1
                let b = sim.butterflies[pIdx]
                #expect(b.perchBlossomID != blossomID)
                #expect(b.claimedBlossomID != blossomID)
                maxPostTakeoffAlt = max(maxPostTakeoffAlt, b.altitude)
                postTakeoffDist = max(postTakeoffDist, hypot(b.position.x - flowerPos.x, b.position.y - flowerPos.y))
            }
        }

        #expect(firstPercherIdx != nil)
        #expect(completedFirstPerch)
        #expect(maxRecoilObserved > 0.01)
        #expect(observedActivities.contains(.settling))
        #expect(observedActivities.contains(.sipping))
        #expect(observedActivities.contains(.basking) || observedActivities.contains(.stepping))
        #expect(minWingOpennessPerched < 0.45)
        #expect(maxWingOpennessPerched > 0.75)
        #expect(minDistPerched >= 12 * scale && maxDistPerched <= 32 * scale)
        #expect(maxTiltWhileSipping > 0.15)
        #expect(maxAnglePerched - minAnglePerched > 0.05)
        #expect(maxPostTakeoffAlt > 0.25)
        #expect(postTakeoffDist > 25 * scale)

        // 2) Drop 2 blossoms simultaneously -> at most 1 butterfly per blossom, and both get claimed
        var twoSim = ButterflyCompanion(bounds: CGSize(width: 1400, height: 900), monitorIndex: 1, seed: 88)
        let f1 = CGPoint(x: 360, y: 320)
        let f2 = CGPoint(x: 1040, y: 580)
        twoSim.handleClick(at: f1, settings: settings)
        twoSim.handleClick(at: f2, settings: settings)
        if twoSim.blossoms.count < 2 {
            twoSim.handleClick(at: CGPoint(x: 700, y: 450), settings: settings)
        }
        #expect(twoSim.blossoms.count >= 2)

        var maxSimultaneousClaims = 0
        for _ in 0..<240 {
            twoSim.step(dt: 0.03, settings: settings)
            let claimedIDs = twoSim.butterflies.compactMap(\.claimedBlossomID)
            let perchedIDs = twoSim.butterflies.compactMap(\.perchBlossomID)
            #expect(claimedIDs.count == Set(claimedIDs).count)
            #expect(perchedIDs.count == Set(perchedIDs).count)
            maxSimultaneousClaims = max(maxSimultaneousClaims, Set(claimedIDs).count)
        }
        #expect(maxSimultaneousClaims >= 2)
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

    @Test func companionRNGHandlesFullIntRangeWithoutOverflow() {
        var rng = CompanionRNG(seed: 0xDEADBEEF, monitorIndex: 0)
        for _ in 0..<20 {
            let a = rng.nextInt(in: 0...Int.max)
            #expect(a >= 0)
            let b = rng.nextInt(in: Int.min...0)
            #expect(b <= 0)
            _ = rng.nextInt(in: Int.min...Int.max)
            let c = rng.nextInt(in: -5...5)
            #expect((-5...5).contains(c))
            #expect(rng.nextInt(in: 7...7) == 7)
        }
    }

    @Test func orbitalCompanionsSteerOutwardWhenInsideTargetRadius() {
        let bounds = CGSize(width: 1440, height: 900)
        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        // Find a dragon monitorIndex whose skyPattern is .celestialOrbit
        let orbitIndex = (0..<8).first {
            DragonCompanion(bounds: bounds, monitorIndex: $0, seed: 42).skyPattern == .celestialOrbit
        }!
        var dragon = DragonCompanion(bounds: bounds, monitorIndex: orbitIndex, seed: 42)
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        // Place dragon well inside its target orbit radius (~306pt) facing tangentially
        dragon.position = CGPoint(x: center.x + 40, y: center.y)
        dragon.angle = .pi * 0.5
        let innerDist = hypot(dragon.position.x - center.x, dragon.position.y - center.y)

        // In .celestialOrbit, negative pull must steer outward back toward targetR (~306pt)
        var maxDist = innerDist
        for _ in 0..<180 {
            dragon.step(dt: 0.03, settings: settings)
            maxDist = max(maxDist, hypot(dragon.position.x - center.x, dragon.position.y - center.y))
        }
        #expect(maxDist > innerDist + 150)
    }

    @Test func butterflyExitsGlideWhenClaimingDistantBlossom() {
        let bounds = CGSize(width: 1440, height: 900)
        var sim = ButterflyCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("glide-test"))
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)

        // Advance until at least one butterfly enters a glide
        var glidingIdx: Int?
        for _ in 0..<200 {
            sim.step(dt: 0.03, settings: settings)
            if let idx = sim.butterflies.firstIndex(where: { $0.glideTimer > 0.1 }) {
                glidingIdx = idx
                break
            }
        }
        guard let idx = glidingIdx else {
            Issue.record("Expected a butterfly to enter glide")
            return
        }
        // Bloom a distant blossom (> 250pt away) and ensure no claiming butterfly stays stuck in glide
        let pos = sim.butterflies[idx].position
        let distant = CGPoint(x: pos.x < bounds.width * 0.5 ? bounds.width - 140 : 140,
                              y: pos.y < bounds.height * 0.5 ? bounds.height - 140 : 140)
        sim.handleClick(at: distant, settings: settings)
        sim.step(dt: 0.03, settings: settings)
        for b in sim.butterflies where b.claimedBlossomID != nil {
            #expect(b.glideTimer == 0)
            #expect(b.wingSpeed > 0)
        }
    }

    @Test func butterflyEdgeBlossomIsClampedAndReachable() {
        let bounds = CGSize(width: 1440, height: 900)
        var sim = ButterflyCompanion(bounds: bounds, monitorIndex: 0, seed: CompanionSeed.hash("edge-blossom"))
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 140)

        sim.handleClick(at: CGPoint(x: 2, y: 2), settings: settings)
        #expect(sim.blossoms.count == 1)
        let blossomPos = sim.blossoms[0].position
        #expect(blossomPos.x >= 50)
        #expect(blossomPos.y >= 55)

        var perched = false
        for _ in 0..<360 {
            sim.step(dt: 0.03, settings: settings)
            if sim.butterflies.contains(where: { $0.perchBlossomID != nil }) {
                perched = true
                break
            }
        }
        #expect(perched)
    }
    @Test func jellyfishTentaclesAndDriftMatchAcrossFrameRates() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        var slow = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 1, seed: 7)
        var fast = slow

        // Mean root-to-tip chord: how far the filaments stream out versus hang and curl
        func meanChord(_ sim: JellyfishCompanion) -> Double {
            var sum = 0.0
            var count = 0.0
            for jelly in sim.jellies {
                for t in jelly.tentacles {
                    sum += hypot(t[t.count - 1].x - t[0].x, t[t.count - 1].y - t[0].y)
                    count += 1
                }
            }
            return sum / count
        }

        var slowChord = 0.0
        var fastChord = 0.0
        for _ in 0..<240 {
            slow.step(dt: 1.0 / 60.0, settings: settings)
            slowChord += meanChord(slow) / 240
            fast.step(dt: 1.0 / 120.0, settings: settings)
            fast.step(dt: 1.0 / 120.0, settings: settings)
            fastChord += meanChord(fast) / 240
        }
        for (a, b) in zip(slow.jellies, fast.jellies) {
            #expect(hypot(a.position.x - b.position.x, a.position.y - b.position.y) < 4)
        }
        #expect(abs(slowChord - fastChord) / fastChord < 0.05)
    }

    @Test func jellyfishJetWakeStreamsTentaclesBackward() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        var sim = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 31)
        for _ in 0..<60 { sim.step(dt: 1.0 / 60.0, settings: settings) }

        // How well each tentacle's root-to-tip chord lines up with the bell's backward axis
        func alignment(_ jelly: JellyfishCompanion.Jelly) -> Double {
            let backX = -cos(jelly.heading)
            let backY = -sin(jelly.heading)
            var sum = 0.0
            for tentacle in jelly.tentacles {
                let root = tentacle[0]
                let tip = tentacle[tentacle.count - 1]
                let len = max(0.0001, hypot(tip.x - root.x, tip.y - root.y))
                sum += ((tip.x - root.x) * backX + (tip.y - root.y) * backY) / len
            }
            return sum / Double(jelly.tentacles.count)
        }

        var jetSum = 0.0
        var jetCount = 0
        var restSum = 0.0
        var restCount = 0
        for _ in 0..<900 {
            sim.step(dt: 1.0 / 60.0, settings: settings)
            for jelly in sim.jellies {
                if jelly.bellContraction > 0.85 {
                    jetSum += alignment(jelly)
                    jetCount += 1
                } else if jelly.bellContraction == 0 {
                    restSum += alignment(jelly)
                    restCount += 1
                }
            }
        }
        #expect(jetCount > 20 && restCount > 20)
        #expect(jetSum / Double(jetCount) > restSum / Double(restCount) + 0.03)
        #expect(jetSum / Double(jetCount) > 0.6)
    }

    @Test func jellyfishAmbientCurrentIsDivergenceFreeAndGentle() {
        let sim = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 2, seed: 4)
        let h = 0.01
        for x in stride(from: 40.0, through: 1400.0, by: 137.0) {
            for y in stride(from: 40.0, through: 860.0, by: 91.0) {
                let du = sim.ambientCurrent(at: CGPoint(x: x + h, y: y)).x - sim.ambientCurrent(at: CGPoint(x: x - h, y: y)).x
                let dv = sim.ambientCurrent(at: CGPoint(x: x, y: y + h)).y - sim.ambientCurrent(at: CGPoint(x: x, y: y - h)).y
                #expect(abs((du + dv) / (2 * h)) < 1e-6)
                let flow = sim.ambientCurrent(at: CGPoint(x: x, y: y))
                #expect(hypot(flow.x, flow.y) < JellyfishCompanion.eddySpeed * 1.6 + JellyfishCompanion.driftSpeed)
            }
        }

        // Plankton is carried by that water while it waits to be eaten
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        var pond = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 2, seed: 4)
        let drop = CGPoint(x: 720, y: 450)
        pond.handleClick(at: drop, settings: settings)
        if pond.plankton.count == 1 {
            let water = pond.ambientCurrent(at: drop)
            pond.step(dt: 1.0 / 60.0, settings: settings)
            if let mote = pond.plankton.first {
                let moved = CGPoint(x: mote.position.x - drop.x, y: mote.position.y - drop.y)
                #expect(abs(moved.x - water.x / 60.0) < 8.5 / 60.0)
                #expect(abs(moved.y - water.y / 60.0) < 6.5 / 60.0)
            }
        }
    }

    @Test func jellyfishBellsBumpApartAndBounceOffTheGlass() {
        let settings = InteractiveWallpaper(isOn: true, style: .jellyfish, strength: 1.0, size: 320)
        let scale = CompanionMath.scaleFactor(for: settings.size)
        var sim = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 11)
        // Pile all three bells onto nearly the same spot
        for i in sim.jellies.indices {
            sim.jellies[i].position = CGPoint(x: 720 + Double(i) * 3, y: 450 + Double(i) * 2)
        }
        for _ in 0..<90 { sim.step(dt: 1.0 / 60.0, settings: settings) }
        for a in 0..<sim.jellies.count {
            for b in (a + 1)..<sim.jellies.count {
                let d = hypot(sim.jellies[a].position.x - sim.jellies[b].position.x,
                              sim.jellies[a].position.y - sim.jellies[b].position.y)
                let contact = (sim.jellies[a].bellRadius + sim.jellies[b].bellRadius) * 1.05 * scale
                #expect(d > contact * 0.9)
            }
        }

        // A jelly driven into the left wall rebounds instead of sticking
        var wall = JellyfishCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 11)
        wall.jellies[0].position = CGPoint(x: 37, y: 450)
        wall.jellies[0].heading = .pi
        wall.jellies[0].velocity = CGPoint(x: -260, y: 0)
        wall.step(dt: 1.0 / 60.0, settings: settings)
        #expect(wall.jellies[0].position.x >= 35)
        #expect(wall.jellies[0].velocity.x > 0)
    }
    @Test func butterflyBreezeGustsSweepDownwindAndCarryTheFlutter() {
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)
        var sim = ButterflyCompanion(bounds: CGSize(width: 1600, height: 1000), monitorIndex: 0, seed: CompanionSeed.hash("breeze"))
        let dt = 1.0 / 30.0
        let center = CGPoint(x: 800, y: 500)

        var speeds: [Double] = []
        var downwindLagSamples: [(up: Double, down: Double)] = []
        var driftSum = 0.0
        var driftCount = 0.0
        var lateralSignChanges = 0
        var lastLateralSign = 0.0
        for _ in 0..<900 {
            sim.step(dt: dt, settings: settings)
            let wind = sim.windVelocity(at: center)
            let windSpeed = hypot(wind.x, wind.y)
            speeds.append(windSpeed)
            let dir = CGPoint(x: wind.x / windSpeed, y: wind.y / windSpeed)
            let up = sim.windVelocity(at: CGPoint(x: center.x - dir.x * 330, y: center.y - dir.y * 330))
            let down = sim.windVelocity(at: CGPoint(x: center.x + dir.x * 330, y: center.y + dir.y * 330))
            downwindLagSamples.append((hypot(up.x, up.y), hypot(down.x, down.y)))

            for (idx, b) in sim.butterflies.enumerated() where b.perchTimer == 0 && b.scatterTimer == 0 {
                let bw = sim.windVelocity(at: b.position)
                let bws = max(0.001, hypot(bw.x, bw.y))
                // Ground velocity minus airspeed along the heading is the downwind drift
                let slipX = b.velocity.x - cos(b.angle) * b.speed
                let slipY = b.velocity.y - sin(b.angle) * b.speed
                driftSum += (slipX * bw.x + slipY * bw.y) / bws
                driftCount += 1
                if idx == 0 {
                    let lateral = (slipX - bw.x * 0.75) * -sin(b.angle) + (slipY - bw.y * 0.75) * cos(b.angle)
                    let sign: Double = lateral > 1 ? 1 : (lateral < -1 ? -1 : 0)
                    if sign != 0 && lastLateralSign != 0 && sign != lastLateralSign { lateralSignChanges += 1 }
                    if sign != 0 { lastLateralSign = sign }
                }
            }
        }
        // Gusty: long calm stretches between sharp gusts
        #expect((speeds.min() ?? 0) < ButterflyCompanion.baseBreeze + 3)
        #expect((speeds.max() ?? 0) > ButterflyCompanion.baseBreeze + ButterflyCompanion.gustPeak * 0.75)

        // The gust front reaches the downwind point about 660 / gustFrontSpeed seconds later
        let expectedLag = Int((660.0 / ButterflyCompanion.gustFrontSpeed / dt).rounded())
        func error(lag: Int) -> Double {
            var sum = 0.0
            for t in 0..<(downwindLagSamples.count - lag) {
                sum += abs(downwindLagSamples[t].up - downwindLagSamples[t + lag].down)
            }
            return sum / Double(downwindLagSamples.count - lag)
        }
        #expect(error(lag: expectedLag) < error(lag: 0) * 0.5)

        // Free fliers drift downwind, and every downstroke kicks them sideways in a zig-zag
        #expect(driftSum / driftCount > 4)
        #expect(lateralSignChanges > 40)
    }

    @Test func butterflyBlossomsSwayWithTheBreeze() {
        let settings = InteractiveWallpaper(isOn: true, style: .butterflies, strength: 1.0, size: 320)
        var sim = ButterflyCompanion(bounds: CGSize(width: 1600, height: 1000), monitorIndex: 2, seed: CompanionSeed.hash("sway"))
        sim.handleClick(at: CGPoint(x: 800, y: 500), settings: settings)
        sim.handleClick(at: CGPoint(x: 300, y: 260), settings: settings)
        #expect(sim.blossoms.count == 2)
        var correlation = 0.0
        var maxSway = 0.0
        for _ in 0..<450 {
            sim.step(dt: 1.0 / 30.0, settings: settings)
            for blossom in sim.blossoms {
                let wind = sim.windVelocity(at: blossom.position)
                correlation += blossom.swayAngle * wind.x
                maxSway = max(maxSway, abs(blossom.swayAngle))
            }
        }
        #expect(correlation > 0)
        #expect(maxSway > 0.05)
        #expect(maxSway <= 0.28)
    }

    @Test func butterflyFlutterKicksMostlyAlternateWithinRange() {
        var alternations = 0
        var previous = ButterflyCompanion.flutterSide(stroke: 0, index: 1)
        for stroke in 1..<2000 {
            let side = ButterflyCompanion.flutterSide(stroke: stroke, index: 1)
            #expect(abs(side) <= 1 && abs(side) >= 0.4)
            if side * previous < 0 { alternations += 1 }
            previous = side
        }
        #expect(alternations > 1000)
        #expect(alternations < 1900)
    }
    @Test func dragonUndulationMatchesAcrossFrameRates() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        var slow = DragonCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 2, seed: 5)
        var fast = slow

        func meanBend(_ d: DragonCompanion) -> Double {
            var sum = 0.0
            for idx in 2..<d.spine.count {
                let a = atan2(d.spine[idx - 1].y - d.spine[idx - 2].y, d.spine[idx - 1].x - d.spine[idx - 2].x)
                let b = atan2(d.spine[idx].y - d.spine[idx - 1].y, d.spine[idx].x - d.spine[idx - 1].x)
                sum += abs(atan2(sin(b - a), cos(b - a)))
            }
            return sum / Double(d.spine.count - 2)
        }

        var slowBend = 0.0
        var fastBend = 0.0
        for _ in 0..<180 {
            slow.step(dt: 1.0 / 60.0, settings: settings)
            fast.step(dt: 1.0 / 120.0, settings: settings)
            fast.step(dt: 1.0 / 120.0, settings: settings)
            slowBend += meanBend(slow) / 180
            fastBend += meanBend(fast) / 180
        }
        #expect(hypot(slow.position.x - fast.position.x, slow.position.y - fast.position.y) < 8)
        #expect(abs(slowBend - fastBend) / fastBend < 0.08)
        // The body visibly snakes: a travelling wave, not a straight rod
        #expect(slowBend > 0.04)
    }

    @Test func dragonTradesSpeedWithHeightAndTurnsWiderWhenFast() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        let scale = CompanionMath.scaleFactor(for: settings.size)
        var sim = DragonCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 17)
        var diveSpeeds: [Double] = []
        var climbSpeeds: [Double] = []
        var worstGrip = 0.0
        for tick in 0..<1500 {
            if tick % 300 == 150 {
                // Pearls and pokes push it into fast, tight manoeuvres too
                sim.handleClick(at: CGPoint(x: 300 + Double(tick % 900), y: 250), settings: settings)
            }
            let speedBefore = sim.speed
            sim.step(dt: 1.0 / 60.0, settings: settings)
            if tick > 60 {
                let climb = sin(sim.angle)
                if climb > 0.6 && sim.pearls.isEmpty && sim.surgeTimer == 0 { diveSpeeds.append(sim.speed) }
                if climb < -0.6 && sim.pearls.isEmpty && sim.surgeTimer == 0 { climbSpeeds.append(sim.speed) }
            }
            // Centripetal acceleration stays inside the grip limit (checked against the speed it turned at)
            worstGrip = max(worstGrip, abs(sim.angularVelocity) * max(60 * scale, speedBefore) / (640 * scale))
            #expect(sim.position.x.isFinite && sim.position.y.isFinite && sim.speed.isFinite)
            #expect(sim.speed >= sim.baseSpeed * 0.45 - 1e-9)
        }
        let dive = diveSpeeds.reduce(0, +) / Double(max(1, diveSpeeds.count))
        let climb = climbSpeeds.reduce(0, +) / Double(max(1, climbSpeeds.count))
        #expect(diveSpeeds.count > 30 && climbSpeeds.count > 30)
        #expect(dive > climb + 25)
        #expect(worstGrip <= 1.0001)
    }

    @Test func dragonDrawsPearlsInAndShedsAnAlternatingWake() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        var sim = DragonCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 1, seed: 23)
        sim.position = CGPoint(x: 500, y: 450)
        sim.angle = 0
        sim.angularVelocity = 0
        sim.handleClick(at: CGPoint(x: 600, y: 450), settings: settings)
        #expect(sim.pearls.count == 1)
        sim.step(dt: 1.0 / 60.0, settings: settings)
        sim.step(dt: 1.0 / 60.0, settings: settings)
        // Pulled back toward the oncoming jaws
        #expect(sim.pearls.first.map { $0.velocity.x < -5 } ?? true)

        var ate = false
        for _ in 0..<60 {
            sim.step(dt: 1.0 / 60.0, settings: settings)
            if sim.pearls.isEmpty { ate = true; break }
        }
        #expect(ate)

        // Fresh wake motes leave the tail on alternating sides and slow down as they drift
        for _ in 0..<40 { sim.step(dt: 1.0 / 60.0, settings: settings) }
        let young = sim.trail.filter { $0.age < 0.12 }
        #expect(young.count >= 3)
        var flips = 0
        for k in 1..<young.count {
            let a = young[k - 1].velocity
            let b = young[k].velocity
            // Shed directions on opposite sides point in roughly opposite lateral directions
            if a.x * b.x + a.y * b.y < 0 { flips += 1 }
        }
        #expect(flips >= young.count - 2)
        let oldest = sim.trail.max { $0.age < $1.age }
        let newest = sim.trail.min { $0.age < $1.age }
        if let oldest, let newest {
            #expect(hypot(oldest.velocity.x, oldest.velocity.y) < hypot(newest.velocity.x, newest.velocity.y))
        }
    }

    @Test func dragonPearlNearTheEdgeIsPlacedInsideTheSky() {
        let settings = InteractiveWallpaper(isOn: true, style: .dragon, strength: 1.0, size: 320)
        var sim = DragonCompanion(bounds: CGSize(width: 1440, height: 900), monitorIndex: 0, seed: 3)
        sim.position = CGPoint(x: 900, y: 600)
        sim.handleClick(at: CGPoint(x: 4, y: 3), settings: settings)
        #expect(sim.pearls.count == 1)
        #expect(sim.pearls[0].position.x >= 75 && sim.pearls[0].position.y >= 75)
    }
}
