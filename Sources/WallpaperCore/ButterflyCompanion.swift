import CoreGraphics
import Foundation

/// Kaleidoscopic butterfly flutter simulation with nectar blossoms & 3D wing flapping (#17).
public struct ButterflyCompanion: Equatable, Sendable {
    public enum Species: String, CaseIterable, Equatable, Sendable {
        case morpho      // Iridescent cobalt-cerulean Blue Morpho
        case monarch     // Vivid tangerine & ebony-veined Monarch
        case luna        // Pale celadon-mint Luna moth/swallowtail
        case swallowtail // Blossom pink & cream Sakura Swallowtail
        case glasswing   // Translucent pearl & rose Glasswing
        case amberwing   // Warm gold & copper Amberwing

        public enum WingShape: String, Equatable, Sendable {
            case classic
            case swallowtail
            case delicate
        }

        public var wingShape: WingShape {
            switch self {
            case .luna, .swallowtail: .swallowtail
            case .glasswing: .delicate
            case .morpho, .monarch, .amberwing: .classic
            }
        }
    }

    public enum FlightPattern: String, CaseIterable, Equatable, Sendable {
        case meadowSwoop
        case spiralDance
        case breezeDrift
        case gardenWeave
    }

    public struct Blossom: Equatable, Sendable {
        public var id: Int
        public var position: CGPoint
        public var age: Double
        public var petalCount: Int
        public var rotation: Double
        public var tintIndex: Int
        public var recoil: Double
        public var recoilVelocity: Double
        public var swayAngle: Double
        public var swayVelocity: Double
        public var isOccupied: Bool

        public init(
            id: Int,
            position: CGPoint,
            age: Double = 0,
            petalCount: Int = 5,
            rotation: Double = 0,
            tintIndex: Int = 0,
            recoil: Double = 0,
            recoilVelocity: Double = 0,
            swayAngle: Double = 0,
            swayVelocity: Double = 0,
            isOccupied: Bool = false
        ) {
            self.id = id
            self.position = position
            self.age = age
            self.petalCount = petalCount
            self.rotation = rotation
            self.tintIndex = tintIndex
            self.recoil = recoil
            self.recoilVelocity = recoilVelocity
            self.swayAngle = swayAngle
            self.swayVelocity = swayVelocity
            self.isOccupied = isOccupied
        }
    }

    public struct Butterfly: Equatable, Sendable {
        public enum PerchActivity: String, Equatable, Sendable {
            case settling
            case sipping
            case basking
            case stepping
            case preparingTakeoff
        }

        public var species: Species
        public var position: CGPoint
        public var velocity: CGPoint
        public var angle: Double
        public var angularVelocity: Double
        public var bankAngle: Double
        public var altitude: Double
        public var wingOpenness: Double
        public var hindWingOpenness: Double
        public var verticalBob: Double
        public var speed: Double
        public var baseSpeed: Double
        public var wingSpan: Double
        public var wingPhase: Double
        public var wanderPhase: Double
        public var wanderFreqA: Double
        public var wanderFreqB: Double
        public var turnBias: Double
        public var perchTimer: Double
        public var perchBlossomID: Int?
        public var claimedBlossomID: Int?
        public var perchActivity: PerchActivity
        public var sippingPulse: Double
        public var scatterTimer: Double
        public var glideTimer: Double
        public var sparkleTimer: Double
        fileprivate var perchElapsed: Double
        fileprivate var perchOrbitAngle: Double
        fileprivate var perchTargetOrbitAngle: Double
        fileprivate var perchRadius: Double
        fileprivate var perchActivityTimer: Double
        fileprivate var perchPollenTimer: Double
        fileprivate var perchStageIndex: Int
        fileprivate var takeoffTimer: Double
        fileprivate var lastVisitedBlossomID: Int?
        fileprivate var revisitCooldown: Double
        fileprivate var hoverCooldown: Double
        fileprivate var glideCooldown: Double
        fileprivate var scatterHeading: Double?
        fileprivate var wanderTarget: CGPoint
        fileprivate var wanderStepCount: Int

        public init(
            species: Species,
            position: CGPoint,
            angle: Double,
            baseSpeed: Double,
            wingSpan: Double,
            wingPhase: Double,
            wanderPhase: Double,
            wanderFreqA: Double,
            wanderFreqB: Double,
            turnBias: Double,
            wanderTarget: CGPoint? = nil,
            wanderStepCount: Int = 0
        ) {
            self.species = species
            self.position = position
            self.velocity = CGPoint(x: cos(angle) * baseSpeed, y: sin(angle) * baseSpeed)
            self.angle = angle
            self.angularVelocity = 0
            self.bankAngle = 0
            self.altitude = 0.65
            self.wingOpenness = 0.78
            self.hindWingOpenness = 0.74
            self.verticalBob = 0
            self.speed = baseSpeed
            self.baseSpeed = baseSpeed
            self.wingSpan = wingSpan
            self.wingPhase = wingPhase
            self.wanderPhase = wanderPhase
            self.wanderFreqA = wanderFreqA
            self.wanderFreqB = wanderFreqB
            self.turnBias = turnBias
            self.perchTimer = 0
            self.perchBlossomID = nil
            self.claimedBlossomID = nil
            self.perchActivity = .settling
            self.sippingPulse = 0
            self.scatterTimer = 0
            self.glideTimer = 0
            self.sparkleTimer = 0
            self.perchElapsed = 0
            self.perchOrbitAngle = 0
            self.perchTargetOrbitAngle = 0
            self.perchRadius = 0
            self.perchActivityTimer = 0
            self.perchPollenTimer = 0
            self.perchStageIndex = 0
            self.takeoffTimer = 0
            self.lastVisitedBlossomID = nil
            self.revisitCooldown = 0
            self.hoverCooldown = 4.5 + Double(abs(Int(wingPhase * 10)) % 5)
            self.glideCooldown = 2.0 + Double(abs(Int(wanderPhase * 10)) % 20) * 0.1
            self.scatterHeading = nil
            self.wanderTarget = wanderTarget ?? CGPoint(x: position.x + cos(angle) * 260, y: position.y + sin(angle) * 180)
            self.wanderStepCount = wanderStepCount
        }
    }

    public private(set) var bounds: CGSize
    public let flightPattern: FlightPattern
    public let orbitDirection: Double
    public private(set) var butterflies: [Butterfly]
    public private(set) var blossoms: [Blossom]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    private var nextBlossomID: Int = 1

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe

        let slot = abs(monitorIndex)
        let patterns = FlightPattern.allCases
        self.flightPattern = patterns[slot % patterns.count]
        self.orbitDirection = (slot % 2 == 0) ? 1.0 : -1.0

        var rng = CompanionRNG(seed: seed, monitorIndex: monitorIndex, salt: 0xB077)
        let quartets: [[Species]] = [
            [.morpho, .monarch, .amberwing, .morpho],
            [.luna, .swallowtail, .glasswing, .luna],
            [.swallowtail, .amberwing, .morpho, .glasswing],
        ]
        var chosenSpecies = quartets[slot % quartets.count]
        if slot >= 3 {
            let all = Species.allCases
            let start = (slot + rng.nextInt(in: 0...(all.count - 1))) % all.count
            chosenSpecies = [
                all[start % all.count],
                all[(start + 1) % all.count],
                all[(start + 3) % all.count],
                all[(start + 4) % all.count],
            ]
        }

        var built: [Butterfly] = []
        for idx in 0..<4 {
            let x = safe.width * rng.nextDouble(in: 0.18...0.82)
            let y = safe.height * rng.nextDouble(in: 0.20...0.80)
            let angle = rng.nextDouble(in: -.pi...(.pi))
            let baseSpeed = rng.nextDouble(in: 68...96)
            let wingSpan = rng.nextDouble(in: 42...54)
            let wingPhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let wanderPhase = rng.nextDouble(in: 0...(2.0 * .pi))
            let freqA = rng.nextDouble(in: 0.55...1.05)
            let freqB = rng.nextDouble(in: 0.25...0.55)
            let bias = orbitDirection * rng.nextDouble(in: 0.18...0.45)
            let targetX = safe.width * rng.nextDouble(in: 0.20...0.80)
            let targetY = safe.height * rng.nextDouble(in: 0.20...0.80)
            built.append(Butterfly(
                species: chosenSpecies[idx],
                position: CGPoint(x: x, y: y),
                angle: angle,
                baseSpeed: baseSpeed,
                wingSpan: wingSpan,
                wingPhase: wingPhase,
                wanderPhase: wanderPhase,
                wanderFreqA: freqA,
                wanderFreqB: freqB,
                turnBias: bias,
                wanderTarget: CGPoint(x: targetX, y: targetY),
                wanderStepCount: idx * 3 + 1
            ))
        }
        self.butterflies = built
        self.blossoms = []
        self.ripples = []
        self.particles = []
    }

    public mutating func resize(to newBounds: CGSize) {
        let safe = CGSize(width: max(newBounds.width, 320), height: max(newBounds.height, 240))
        bounds = safe
        for i in butterflies.indices {
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
            butterflies[i].wanderTarget = clampToSafeArea(butterflies[i].wanderTarget)
        }
        for i in blossoms.indices {
            blossoms[i].position = clampToSafeArea(blossoms[i].position)
        }
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        let scale = CompanionMath.scaleFactor(for: settings.size)
        let hitRadius = 44 * scale
        var scatteredAny = false

        for i in butterflies.indices {
            let dist = hypot(point.x - butterflies[i].position.x, point.y - butterflies[i].position.y)
            if dist <= hitRadius {
                if let bid = butterflies[i].perchBlossomID ?? butterflies[i].claimedBlossomID {
                    if butterflies[i].perchBlossomID == bid,
                       let bIdx = blossoms.firstIndex(where: { $0.id == bid }) {
                        blossoms[bIdx].recoilVelocity += 3.0
                    }
                    butterflies[i].lastVisitedBlossomID = bid
                    butterflies[i].revisitCooldown = 2.5
                }
                butterflies[i].scatterTimer = 0.90
                butterflies[i].glideTimer = 0
                butterflies[i].perchTimer = 0
                butterflies[i].perchBlossomID = nil
                butterflies[i].claimedBlossomID = nil
                butterflies[i].takeoffTimer = 0
                butterflies[i].sippingPulse = 0
                butterflies[i].perchActivity = .settling
                let away = atan2(butterflies[i].position.y - point.y, butterflies[i].position.x - point.x)
                butterflies[i].scatterHeading = away + (i % 2 == 0 ? 0.45 : -0.45)
                butterflies[i].angularVelocity += (i % 2 == 0 ? 2.4 : -2.4)
                scatteredAny = true
            }
        }

        if scatteredAny {
            ripples.append(CompanionRipple(center: point, duration: 0.85, maxRadius: 96 * scale, tint: .rose))
            for i in 0..<8 {
                let ang = Double(i) / 8.0 * 2.0 * .pi
                let kind: CompanionParticle.Kind = (i % 2 == 0) ? .sparkle : .petal
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 85 * scale, y: sin(ang) * 75 * scale - 22),
                    age: 0, duration: 0.85, size: 9 * scale, kind: kind
                ))
            }
        } else {
            let blossomID = nextBlossomID
            nextBlossomID += 1
            let blossom = Blossom(
                id: blossomID,
                position: point,
                age: 0,
                petalCount: 5 + (blossomID % 2),
                rotation: Double(blossomID) * 0.72,
                tintIndex: blossomID % 4
            )
            blossoms.append(blossom)
            if blossoms.count > 6 {
                let removedID = blossoms.removeFirst().id
                for idx in butterflies.indices {
                    if butterflies[idx].perchBlossomID == removedID || butterflies[idx].claimedBlossomID == removedID {
                        butterflies[idx].perchBlossomID = nil
                        butterflies[idx].claimedBlossomID = nil
                        butterflies[idx].perchTimer = 0
                        butterflies[idx].sippingPulse = 0
                        butterflies[idx].perchActivity = .settling
                    }
                }
            }
            ripples.append(CompanionRipple(center: point, duration: 0.90, maxRadius: 84 * scale, tint: .gold))
            for i in 0..<5 {
                let ang = Double(i) / 5.0 * 2.0 * .pi + 0.2
                particles.append(CompanionParticle(
                    position: point,
                    velocity: CGPoint(x: cos(ang) * 38 * scale, y: sin(ang) * 32 * scale - 16),
                    age: 0, duration: 0.95, size: 8 * scale, kind: .petal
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

        // 1. Advance blossoms: ambient rotation & damped harmonic springs for recoil/sway
        for i in blossoms.indices {
            blossoms[i].age += dt
            blossoms[i].rotation += dt * (blossoms[i].isOccupied ? 0.035 : 0.14)

            let recoilAcc = -46.0 * blossoms[i].recoil - 8.5 * blossoms[i].recoilVelocity
            blossoms[i].recoilVelocity += recoilAcc * dt
            blossoms[i].recoil += blossoms[i].recoilVelocity * dt
            blossoms[i].recoil = min(1.0, max(-0.35, blossoms[i].recoil))

            let swayAcc = -30.0 * blossoms[i].swayAngle - 6.5 * blossoms[i].swayVelocity
            blossoms[i].swayVelocity += swayAcc * dt
            blossoms[i].swayAngle += blossoms[i].swayVelocity * dt
            blossoms[i].swayAngle = min(0.32, max(-0.32, blossoms[i].swayAngle))

            blossoms[i].isOccupied = false
        }

        // 2. Expire aged blossoms cleanly
        let expiredIDs = Set(blossoms.filter { $0.age >= 16.0 }.map(\.id))
        if !expiredIDs.isEmpty {
            blossoms.removeAll { expiredIDs.contains($0.id) }
            for i in butterflies.indices {
                if let pid = butterflies[i].perchBlossomID, expiredIDs.contains(pid) {
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].perchTimer = 0
                    butterflies[i].sippingPulse = 0
                    butterflies[i].perchActivity = .settling
                }
                if let cid = butterflies[i].claimedBlossomID, expiredIDs.contains(cid) {
                    butterflies[i].claimedBlossomID = nil
                }
            }
        }

        // 3. Tick revisit cooldowns & takeoff climb timers
        for i in butterflies.indices {
            butterflies[i].revisitCooldown = max(0, butterflies[i].revisitCooldown - dt)
            butterflies[i].takeoffTimer = max(0, butterflies[i].takeoffTimer - dt)
            if butterflies[i].revisitCooldown == 0 {
                butterflies[i].lastVisitedBlossomID = nil
            }
        }

        // 4. Enforce exclusive 1-butterfly-per-flower invariant
        var claimedBlossomIDs: Set<Int> = []
        for i in butterflies.indices {
            if butterflies[i].perchTimer > 0 {
                if let pid = butterflies[i].perchBlossomID,
                   !claimedBlossomIDs.contains(pid),
                   let bIdx = blossoms.firstIndex(where: { $0.id == pid }) {
                    butterflies[i].claimedBlossomID = pid
                    claimedBlossomIDs.insert(pid)
                    blossoms[bIdx].isOccupied = true
                    if blossoms[bIdx].age >= 14.2 {
                        butterflies[i].perchTimer = min(butterflies[i].perchTimer, 0.35)
                    }
                } else {
                    butterflies[i].perchTimer = 0
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].claimedBlossomID = nil
                    butterflies[i].sippingPulse = 0
                    butterflies[i].perchActivity = .settling
                }
            } else if let cid = butterflies[i].claimedBlossomID {
                if butterflies[i].scatterTimer == 0,
                   butterflies[i].takeoffTimer == 0,
                   !claimedBlossomIDs.contains(cid),
                   let blossom = blossoms.first(where: { $0.id == cid }),
                   blossom.age < 14.2,
                   !(butterflies[i].lastVisitedBlossomID == cid && butterflies[i].revisitCooldown > 0) {
                    claimedBlossomIDs.insert(cid)
                } else {
                    butterflies[i].claimedBlossomID = nil
                }
            }
        }

        // Assign each unclaimed fresh blossom to at most one nearest available butterfly
        for bIdx in blossoms.indices {
            let blossom = blossoms[bIdx]
            guard blossom.age < 13.5, !claimedBlossomIDs.contains(blossom.id) else { continue }
            var bestButterflyIdx: Int?
            var bestDist = Double.greatestFiniteMagnitude
            for i in butterflies.indices {
                guard butterflies[i].claimedBlossomID == nil,
                      butterflies[i].perchTimer == 0,
                      butterflies[i].scatterTimer == 0,
                      butterflies[i].takeoffTimer == 0,
                      !(butterflies[i].lastVisitedBlossomID == blossom.id && butterflies[i].revisitCooldown > 0)
                else { continue }
                let d = hypot(blossom.position.x - butterflies[i].position.x,
                              blossom.position.y - butterflies[i].position.y)
                if d < bestDist {
                    bestDist = d
                    bestButterflyIdx = i
                }
            }
            if let winner = bestButterflyIdx {
                butterflies[winner].claimedBlossomID = blossom.id
                claimedBlossomIDs.insert(blossom.id)
            }
        }

        let snapshot = butterflies
        let center = CGPoint(x: bounds.width * 0.5, y: bounds.height * 0.5)
        let marginX = max(85.0, bounds.width * 0.18)
        let marginY = max(85.0, bounds.height * 0.18)
        let minDim = min(bounds.width, bounds.height)

        for i in butterflies.indices {
            butterflies[i].wanderPhase += dt
            butterflies[i].sparkleTimer += dt

            // 5. On-flower perch physics: settling -> sipping -> basking -> stepping -> preparingTakeoff
            if butterflies[i].perchTimer > 0,
               let bid = butterflies[i].perchBlossomID,
               let bIdx = blossoms.firstIndex(where: { $0.id == bid }) {
                butterflies[i].perchTimer = max(0, butterflies[i].perchTimer - dt)
                butterflies[i].perchElapsed += dt
                butterflies[i].perchActivityTimer = max(0, butterflies[i].perchActivityTimer - dt)
                butterflies[i].perchPollenTimer = max(0, butterflies[i].perchPollenTimer - dt)

                // Ride the blossom's ambient rotation smoothly
                let ambientSpin = dt * 0.035
                butterflies[i].perchOrbitAngle += ambientSpin
                butterflies[i].perchTargetOrbitAngle += ambientSpin

                butterflies[i].speed *= exp(-10.0 * dt)
                butterflies[i].velocity.x *= exp(-10.0 * dt)
                butterflies[i].velocity.y *= exp(-10.0 * dt)
                butterflies[i].angularVelocity *= exp(-10.0 * dt)
                butterflies[i].bankAngle += (0.0 - butterflies[i].bankAngle) * min(1, dt * 8)
                butterflies[i].altitude += (0.0 - butterflies[i].altitude) * min(1, dt * 10)

                // Transitions between perched activities
                if butterflies[i].perchTimer <= 0.36 {
                    butterflies[i].perchActivity = .preparingTakeoff
                } else if butterflies[i].perchActivityTimer <= 0 {
                    switch butterflies[i].perchActivity {
                    case .settling:
                        butterflies[i].perchActivity = .sipping
                        butterflies[i].perchActivityTimer = 1.15 + Double((i + bid) % 4) * 0.12
                        butterflies[i].perchStageIndex = 1
                    case .sipping:
                        if butterflies[i].perchStageIndex == 1 || (butterflies[i].perchStageIndex % 2 == 1) {
                            butterflies[i].perchActivity = .basking
                            butterflies[i].perchActivityTimer = 1.05 + Double((i * 3 + bid) % 4) * 0.1
                        } else {
                            let stepDir: Double = ((i + butterflies[i].perchStageIndex) % 2 == 0) ? 1.0 : -1.0
                            let deltaOrbit = stepDir * (0.70 + 0.25 * (0.5 + 0.5 * sin(butterflies[i].wanderPhase)))
                            butterflies[i].perchTargetOrbitAngle = butterflies[i].perchOrbitAngle + deltaOrbit
                            butterflies[i].perchActivity = .stepping
                            butterflies[i].perchActivityTimer = 0.72
                            blossoms[bIdx].recoilVelocity += 1.65
                            blossoms[bIdx].swayVelocity += stepDir * 0.90
                        }
                        butterflies[i].perchStageIndex += 1
                    case .basking:
                        let stepDir: Double = ((i + butterflies[i].perchStageIndex) % 2 == 0) ? 1.0 : -1.0
                        let deltaOrbit = stepDir * (0.74 + 0.28 * (0.5 + 0.5 * cos(butterflies[i].wanderPhase)))
                        butterflies[i].perchTargetOrbitAngle = butterflies[i].perchOrbitAngle + deltaOrbit
                        butterflies[i].perchActivity = .stepping
                        butterflies[i].perchActivityTimer = 0.75
                        butterflies[i].perchStageIndex += 1
                        blossoms[bIdx].recoilVelocity += 1.65
                        blossoms[bIdx].swayVelocity += stepDir * 0.90
                    case .stepping:
                        butterflies[i].perchActivity = .sipping
                        butterflies[i].perchActivityTimer = 1.05 + Double((i + bid) % 3) * 0.14
                        butterflies[i].perchStageIndex += 1
                        particles.append(CompanionParticle(
                            position: blossoms[bIdx].position,
                            velocity: CGPoint(x: cos(butterflies[i].perchOrbitAngle) * 16 * scale, y: -14 * scale),
                            age: 0, duration: 0.70, size: 5.5 * scale, kind: .sparkle
                        ))
                    case .preparingTakeoff:
                        break
                    }
                }

                // Activity-specific kinematics: wing folds, basking open holds, petal micro-steps & nectar sips
                var targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + .pi
                var targetFore = 0.28
                var targetHind = 0.30
                var wingRate = 6.0
                var radialOffset = 0.0

                switch butterflies[i].perchActivity {
                case .settling:
                    targetFore = 0.28
                    targetHind = 0.32
                    wingRate = 7.0
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .sipping:
                    let breath = 0.5 + 0.5 * sin(butterflies[i].perchElapsed * 2.1)
                    targetFore = 0.22 + 0.09 * breath
                    targetHind = 0.25 + 0.08 * breath
                    wingRate = 5.5
                    let sipTarget = 0.5 + 0.5 * sin(butterflies[i].perchElapsed * 5.2)
                    butterflies[i].sippingPulse += (sipTarget - butterflies[i].sippingPulse) * min(1, dt * 8)
                    if butterflies[i].perchPollenTimer <= 0 {
                        butterflies[i].perchPollenTimer = 0.95
                        let pollenAng = butterflies[i].perchOrbitAngle + .pi * 0.35
                        particles.append(CompanionParticle(
                            position: blossoms[bIdx].position,
                            velocity: CGPoint(x: cos(pollenAng) * 14 * scale, y: -16 * scale),
                            age: 0, duration: 0.72, size: 5.5 * scale, kind: .sparkle
                        ))
                    }

                case .basking:
                    targetFore = 0.91 + 0.05 * sin(butterflies[i].perchElapsed * 1.6)
                    targetHind = 0.87 + 0.05 * sin(butterflies[i].perchElapsed * 1.6 - 0.3)
                    wingRate = 3.5
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .stepping:
                    let orbitDiff = atan2(
                        sin(butterflies[i].perchTargetOrbitAngle - butterflies[i].perchOrbitAngle),
                        cos(butterflies[i].perchTargetOrbitAngle - butterflies[i].perchOrbitAngle)
                    )
                    butterflies[i].perchOrbitAngle += orbitDiff * min(1, dt * 4.2)
                    let progress = 1.0 - min(1.0, butterflies[i].perchActivityTimer / 0.75)
                    radialOffset = sin(progress * .pi) * 2.4 * scale
                    let tangentBias = min(0.75, max(-0.75, orbitDiff * 1.1))
                    targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + .pi + tangentBias
                    targetFore = 0.45 + 0.22 * sin(butterflies[i].perchElapsed * 8.5)
                    targetHind = 0.48 + 0.20 * sin(butterflies[i].perchElapsed * 8.5 - 0.25)
                    wingRate = 10.0
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .preparingTakeoff:
                    let turnOut = (butterflies[i].turnBias >= 0 ? 0.58 : -0.58)
                    targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + .pi + turnOut
                    targetFore = 0.22
                    targetHind = 0.25
                    wingRate = 9.0
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 10)
                }

                butterflies[i].wingOpenness += (targetFore - butterflies[i].wingOpenness) * min(1, dt * wingRate)
                butterflies[i].hindWingOpenness += (targetHind - butterflies[i].hindWingOpenness) * min(1, dt * max(2.8, wingRate * 0.82))

                let headingErr = atan2(sin(targetHeading - butterflies[i].angle), cos(targetHeading - butterflies[i].angle))
                butterflies[i].angle += headingErr * min(1, dt * 4.5)

                let effOrbit = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle
                let perchR = max(3.5 * scale, butterflies[i].perchRadius + radialOffset - butterflies[i].sippingPulse * 1.8 * scale)
                let target = CGPoint(
                    x: blossoms[bIdx].position.x + cos(effOrbit) * perchR,
                    y: blossoms[bIdx].position.y + sin(effOrbit) * perchR
                )
                butterflies[i].position.x += (target.x - butterflies[i].position.x) * min(1, dt * 12)
                butterflies[i].position.y += (target.y - butterflies[i].position.y) * min(1, dt * 12)
                butterflies[i].verticalBob = min(8.0, max(-8.0, blossoms[bIdx].recoil * 2.6 * scale))

                // Smooth buoyant liftoff once perch completes
                if butterflies[i].perchTimer == 0 {
                    blossoms[bIdx].recoilVelocity += 3.6
                    blossoms[bIdx].swayVelocity -= (butterflies[i].turnBias >= 0 ? 1.0 : -1.0) * 1.15
                    butterflies[i].lastVisitedBlossomID = bid
                    butterflies[i].revisitCooldown = 5.5
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].claimedBlossomID = nil
                    butterflies[i].takeoffTimer = 0.55
                    butterflies[i].perchActivity = .settling
                    butterflies[i].sippingPulse = 0
                    butterflies[i].hoverCooldown = 6.0
                    butterflies[i].glideCooldown = 2.6
                    butterflies[i].wingPhase = .pi * 0.15
                    let launchSpeed = butterflies[i].baseSpeed * 0.85 * energy
                    butterflies[i].speed = launchSpeed
                    butterflies[i].velocity = CGPoint(
                        x: cos(butterflies[i].angle) * launchSpeed,
                        y: sin(butterflies[i].angle) * launchSpeed
                    )
                    for p in 0..<2 {
                        let backAng = butterflies[i].angle + .pi + (p == 0 ? 0.35 : -0.35)
                        particles.append(CompanionParticle(
                            position: butterflies[i].position,
                            velocity: CGPoint(x: cos(backAng) * 24 * scale, y: -18 * scale),
                            age: 0, duration: 0.72, size: 6 * scale, kind: .sparkle
                        ))
                    }
                }
                continue
            }

            var desiredAngle = butterflies[i].angle
            var targetSpeed = butterflies[i].baseSpeed * energy
            var torqueGain = 8.2 * energy
            var maxOmega = 1.55 * energy
            var approachingBlossom = false
            var flaringLanding = false

            if butterflies[i].scatterTimer > 0 {
                butterflies[i].scatterTimer = max(0, butterflies[i].scatterTimer - dt)
                if butterflies[i].scatterTimer == 0 {
                    butterflies[i].scatterHeading = nil
                }
                let spiralTurn = orbitDirection * (1.4 + Double(i % 2) * 0.5) * dt
                if let sh = butterflies[i].scatterHeading {
                    let nextSh = sh + spiralTurn
                    butterflies[i].scatterHeading = nextSh
                    desiredAngle = nextSh
                } else {
                    desiredAngle = butterflies[i].angle + spiralTurn
                }
                targetSpeed = butterflies[i].baseSpeed * 2.20 * energy
                torqueGain = 18.0 * energy
                maxOmega = 3.8 * energy
                butterflies[i].altitude += (0.92 - butterflies[i].altitude) * min(1, dt * 4)

                if butterflies[i].sparkleTimer >= 0.09 {
                    butterflies[i].sparkleTimer = 0
                    particles.append(CompanionParticle(
                        position: butterflies[i].position,
                        velocity: CGPoint(x: -cos(butterflies[i].angle) * 22, y: -10),
                        age: 0, duration: 0.65, size: 7 * scale, kind: .sparkle
                    ))
                }
            } else if butterflies[i].takeoffTimer > 0 {
                // Buoyant upward-curving climb away from the flower
                desiredAngle = butterflies[i].angle + butterflies[i].turnBias * 0.55
                targetSpeed = butterflies[i].baseSpeed * 1.18 * energy
                torqueGain = 9.0 * energy
                maxOmega = 1.8 * energy
                butterflies[i].altitude = min(0.68, butterflies[i].altitude + dt * 1.15)
            } else if let cid = butterflies[i].claimedBlossomID,
                      let bIdx = blossoms.firstIndex(where: { $0.id == cid }) {
                let blossom = blossoms[bIdx]
                let approachAngle = atan2(butterflies[i].position.y - blossom.position.y,
                                          butterflies[i].position.x - blossom.position.x)
                let landingRadius = 8.0 * scale
                let target = CGPoint(
                    x: blossom.position.x + cos(approachAngle) * landingRadius,
                    y: blossom.position.y + sin(approachAngle) * landingRadius
                )
                let dx = target.x - butterflies[i].position.x
                let dy = target.y - butterflies[i].position.y
                let dist = hypot(dx, dy)
                if dist <= 13 * scale {
                    let orbitAng = atan2(butterflies[i].position.y - blossom.position.y,
                                         butterflies[i].position.x - blossom.position.x)
                    let landR = min(10.5 * scale, max(5.5 * scale,
                                    hypot(butterflies[i].position.x - blossom.position.x,
                                          butterflies[i].position.y - blossom.position.y)))
                    butterflies[i].perchTimer = 3.8 + Double((i * 11 + blossom.id * 7) % 14) * 0.1
                    butterflies[i].perchBlossomID = blossom.id
                    butterflies[i].claimedBlossomID = blossom.id
                    butterflies[i].perchElapsed = 0
                    butterflies[i].perchActivity = .settling
                    butterflies[i].perchActivityTimer = 0.36
                    butterflies[i].perchOrbitAngle = orbitAng
                    butterflies[i].perchTargetOrbitAngle = orbitAng
                    butterflies[i].perchRadius = landR
                    butterflies[i].perchPollenTimer = 0.55
                    butterflies[i].perchStageIndex = 0
                    butterflies[i].sippingPulse = 0
                    butterflies[i].glideTimer = 0
                    blossoms[bIdx].recoilVelocity += 4.6
                    blossoms[bIdx].swayVelocity += (butterflies[i].turnBias >= 0 ? 1.0 : -1.0) * 1.45
                    blossoms[bIdx].isOccupied = true
                    for p in 0..<3 {
                        let ang = Double(p) * (2.0 * .pi / 3.0) + butterflies[i].angle
                        particles.append(CompanionParticle(
                            position: blossom.position,
                            velocity: CGPoint(x: cos(ang) * 22 * scale, y: -18 * scale),
                            age: 0, duration: 0.78, size: 6.5 * scale, kind: p == 0 ? .petal : .sparkle
                        ))
                    }
                    continue
                }
                approachingBlossom = dist <= 110 * scale
                flaringLanding = dist <= 38 * scale
                desiredAngle = atan2(dy, dx) + (approachingBlossom ? 0.0 : sin(butterflies[i].wanderPhase * 1.6) * 0.20)
                if approachingBlossom {
                    let decel = pow(min(1.0, max(0.18, dist / (105.0 * scale))), 0.78)
                    targetSpeed = butterflies[i].baseSpeed * 1.25 * decel * energy
                    butterflies[i].glideTimer = 0
                    butterflies[i].altitude += (0.02 - butterflies[i].altitude) * min(1, dt * 5.0)
                    butterflies[i].verticalBob += (0.0 - butterflies[i].verticalBob) * min(1, dt * 7.0)
                    torqueGain = 14.0 * energy
                    maxOmega = 2.6 * energy
                } else {
                    targetSpeed = butterflies[i].baseSpeed * 1.45 * energy
                    torqueGain = 11.0 * energy
                    maxOmega = 2.1 * energy
                }
            } else {
                switch flightPattern {
                case .meadowSwoop:
                    let target = butterflies[i].wanderTarget
                    let dx = target.x - butterflies[i].position.x
                    let dy = target.y - butterflies[i].position.y
                    if hypot(dx, dy) < 95 * scale {
                        butterflies[i].wanderStepCount += 1
                        butterflies[i].wanderTarget = nextWaypoint(
                            from: butterflies[i].position,
                            step: butterflies[i].wanderStepCount,
                            index: i
                        )
                    }
                    let sway = sin(butterflies[i].wanderPhase * 0.9 + Double(i)) * 0.36
                    desiredAngle = atan2(dy, dx) + sway
                case .spiralDance:
                    let dx = butterflies[i].position.x - center.x
                    let dy = butterflies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let targetR = minDim * (0.31 + 0.05 * sin(butterflies[i].wanderPhase * 0.45 + Double(i)))
                    let tangent = radial + orbitDirection * (.pi * 0.5)
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.38)))
                    desiredAngle = CompanionMath.blendAngle(tangent, radial + .pi, weight: pull)
                        + sin(butterflies[i].wanderPhase * 1.1) * 0.22
                case .breezeDrift:
                    // Wide cross-monitor gliding sweeps riding a slowly shifting thermal current
                    let breezeHeading = sin(butterflies[i].wanderPhase * 0.14 + Double(i) * 0.4) * .pi * 0.85 * orbitDirection
                    let wave = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA + Double(i)) * 0.42
                    desiredAngle = breezeHeading + wave
                    targetSpeed = butterflies[i].baseSpeed * (0.85 + 0.25 * sin(butterflies[i].wanderPhase * 0.45)) * energy
                case .gardenWeave:
                    let target = butterflies[i].wanderTarget
                    let dx = target.x - butterflies[i].position.x
                    let dy = target.y - butterflies[i].position.y
                    let dist = hypot(dx, dy)
                    if dist < 85 * scale {
                        butterflies[i].wanderStepCount += 1
                        butterflies[i].wanderTarget = nextWaypoint(
                            from: butterflies[i].position,
                            step: butterflies[i].wanderStepCount,
                            index: i
                        )
                    }
                    // Slow gently into a buoyant circling hover near waypoints without freezing mid-air
                    butterflies[i].hoverCooldown -= dt
                    if butterflies[i].hoverCooldown <= 0 {
                        butterflies[i].hoverCooldown = 7.5
                    }
                    let isBuoyantHover = butterflies[i].hoverCooldown > 5.8
                    if isBuoyantHover {
                        targetSpeed *= 0.52
                    }
                    let weave = sin(butterflies[i].wanderPhase * 0.85 + Double(i)) * 0.45
                    desiredAngle = atan2(dy, dx) + weave
                }
            }

            // Gently steer free butterflies around occupied blossoms so they never crowd a perched sibling
            if butterflies[i].claimedBlossomID == nil && butterflies[i].scatterTimer == 0 {
                let avoidRadius = 88 * scale
                for blossom in blossoms where blossom.isOccupied {
                    let dx = butterflies[i].position.x - blossom.position.x
                    let dy = butterflies[i].position.y - blossom.position.y
                    let d = hypot(dx, dy)
                    if d > 1 && d < avoidRadius {
                        let away = atan2(dy, dx)
                        desiredAngle = CompanionMath.blendAngle(desiredAngle, away, weight: (avoidRadius - d) / avoidRadius * 0.50)
                    }
                }
            }

            // Soft separation from sibling butterflies
            if !approachingBlossom {
                for (j, other) in snapshot.enumerated() where j != i {
                    let dx = butterflies[i].position.x - other.position.x
                    let dy = butterflies[i].position.y - other.position.y
                    let d = hypot(dx, dy)
                    let avoid = 72 * scale
                    if d > 1 && d < avoid {
                        let away = atan2(dy, dx)
                        desiredAngle = CompanionMath.blendAngle(desiredAngle, away, weight: (avoid - d) / avoid * 0.45)
                    }
                }
            }

            // Continuous quadratic soft boundary steering field
            let pos = butterflies[i].position
            let leftF = max(0, (marginX - pos.x) / marginX)
            let rightF = max(0, (pos.x - (bounds.width - marginX)) / marginX)
            let topF = max(0, (marginY - pos.y) / marginY)
            let bottomF = max(0, (pos.y - (bounds.height - marginY)) / marginY)
            let edgeFactor = min(1.0, hypot(max(leftF, rightF), max(topF, bottomF)))
            if edgeFactor > 0.001 && !approachingBlossom {
                let inward = atan2(center.y - pos.y, center.x - pos.x)
                desiredAngle = CompanionMath.blendAngle(desiredAngle, inward, weight: edgeFactor * edgeFactor * 0.88)
            }

            // Damped angular velocity & smooth 3D bankAngle (no abrupt spins)
            let angleErr = atan2(sin(desiredAngle - butterflies[i].angle), cos(desiredAngle - butterflies[i].angle))
            butterflies[i].angularVelocity += angleErr * torqueGain * dt
            butterflies[i].angularVelocity *= exp(-5.5 * dt)
            butterflies[i].angularVelocity = min(maxOmega, max(-maxOmega, butterflies[i].angularVelocity))
            butterflies[i].angle += butterflies[i].angularVelocity * dt

            let rawBank = min(1.0, max(-1.0, butterflies[i].angularVelocity / 1.8))
            let targetBank = approachingBlossom ? rawBank * 0.25 : rawBank
            butterflies[i].bankAngle += (targetBank - butterflies[i].bankAngle) * min(1, dt * 7)

            // Intermittent buoyant glides vs. wingbeat lift
            if butterflies[i].scatterTimer <= 0 && !approachingBlossom && butterflies[i].claimedBlossomID == nil && butterflies[i].takeoffTimer <= 0 {
                if butterflies[i].glideTimer > 0 {
                    butterflies[i].glideTimer = max(0, butterflies[i].glideTimer - dt)
                } else {
                    butterflies[i].glideCooldown -= dt
                    if butterflies[i].glideCooldown <= 0 {
                        let baseGlide = (flightPattern == .breezeDrift) ? 0.62 : 0.46
                        butterflies[i].glideTimer = baseGlide + 0.35 * (0.5 + 0.5 * sin(butterflies[i].wanderPhase))
                        butterflies[i].glideCooldown = 2.0 + Double((i * 7 + Int(butterflies[i].wanderPhase * 3)) % 20) * 0.1
                    }
                }
            }

            let isGliding = butterflies[i].glideTimer > 0 && butterflies[i].scatterTimer <= 0 && !approachingBlossom && butterflies[i].takeoffTimer <= 0
            if flaringLanding {
                // Air-braking wing flare just before touching down onto the petal
                butterflies[i].wingOpenness += (0.84 - butterflies[i].wingOpenness) * min(1, dt * 10)
                butterflies[i].hindWingOpenness += (0.80 - butterflies[i].hindWingOpenness) * min(1, dt * 10)
            } else if isGliding {
                let targetOpen = 0.90 + 0.04 * sin(butterflies[i].wanderPhase * 3.5)
                butterflies[i].wingOpenness += (targetOpen - butterflies[i].wingOpenness) * min(1, dt * 10)
                butterflies[i].hindWingOpenness += (targetOpen - butterflies[i].hindWingOpenness) * min(1, dt * 10)
                butterflies[i].altitude = min(1.0, max(0.20, butterflies[i].altitude - 0.16 * dt))
                butterflies[i].verticalBob += (2.5 * scale - butterflies[i].verticalBob) * min(1, dt * 4)
                targetSpeed *= 0.85
            } else {
                let baseFlap = butterflies[i].takeoffTimer > 0 ? 21.0 : 16.0
                let flapRate = (butterflies[i].scatterTimer > 0 ? 24.0 : baseFlap) * energy
                butterflies[i].wingPhase += dt * flapRate
                let foreWave = 0.82 * sin(butterflies[i].wingPhase) + 0.18 * sin(butterflies[i].wingPhase * 2.0)
                let hindWave = 0.82 * sin(butterflies[i].wingPhase - 0.28) + 0.18 * sin((butterflies[i].wingPhase - 0.28) * 2.0)
                let targetFore = min(1.0, max(0.14, 0.56 + 0.43 * foreWave))
                let targetHind = min(1.0, max(0.14, 0.56 + 0.43 * hindWave))
                butterflies[i].wingOpenness += (targetFore - butterflies[i].wingOpenness) * min(1, dt * 18)
                butterflies[i].hindWingOpenness += (targetHind - butterflies[i].hindWingOpenness) * min(1, dt * 18)
                let downstroke = max(0.0, -cos(butterflies[i].wingPhase))
                if !approachingBlossom && butterflies[i].takeoffTimer <= 0 {
                    butterflies[i].altitude = min(1.0, max(0.22, butterflies[i].altitude + (downstroke * 0.40 - 0.14) * dt))
                    let targetBob = sin(butterflies[i].wingPhase - 0.5) * 4.5 * scale
                    butterflies[i].verticalBob += (targetBob - butterflies[i].verticalBob) * min(1, dt * 12)
                } else if butterflies[i].takeoffTimer > 0 {
                    let targetBob = sin(butterflies[i].wingPhase - 0.5) * 3.0 * scale
                    butterflies[i].verticalBob += (targetBob - butterflies[i].verticalBob) * min(1, dt * 12)
                }
                targetSpeed *= (0.76 + 0.42 * downstroke)
            }

            butterflies[i].speed += (targetSpeed - butterflies[i].speed) * min(1, dt * 6)
            let desiredVx = cos(butterflies[i].angle) * butterflies[i].speed
            let desiredVy = sin(butterflies[i].angle) * butterflies[i].speed
            butterflies[i].velocity.x += (desiredVx - butterflies[i].velocity.x) * min(1, dt * 8)
            butterflies[i].velocity.y += (desiredVy - butterflies[i].velocity.y) * min(1, dt * 8)

            butterflies[i].position.x += butterflies[i].velocity.x * dt
            butterflies[i].position.y += butterflies[i].velocity.y * dt
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
        }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            particles[i].age += dt
            particles[i].position.x += particles[i].velocity.x * dt
            particles[i].position.y += particles[i].velocity.y * dt
            particles[i].velocity.y += 28 * dt
            particles[i].velocity.x *= (1.0 - 1.4 * dt)
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    private func nextWaypoint(from current: CGPoint, step: Int, index: Int) -> CGPoint {
        let angle = Double(step) * 2.39996 + Double(index) * 1.57
        let rx = max(140.0, bounds.width * 0.34)
        let ry = max(110.0, bounds.height * 0.30)
        let candidate = CGPoint(
            x: bounds.width * 0.5 + cos(angle) * rx,
            y: bounds.height * 0.5 + sin(angle * 1.15) * ry
        )
        return clampToSafeArea(candidate)
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        let minX = min(55.0, bounds.width * 0.12)
        let maxX = max(minX, bounds.width - minX)
        let minY = min(60.0, bounds.height * 0.13)
        let maxY = max(minY, bounds.height - minY)
        return CGPoint(
            x: min(maxX, max(minX, point.x)),
            y: min(maxY, max(minY, point.y))
        )
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
