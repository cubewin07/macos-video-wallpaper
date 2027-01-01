import CoreGraphics
import Foundation

/// Kaleidoscopic butterfly flutter simulation with nectar blossoms & 3D wing flapping (#17).
public struct ButterflyCompanion: Equatable, DesktopCompanion {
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

        public var bendAngle: Double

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
            isOccupied: Bool = false,
            bendAngle: Double = 0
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
            self.bendAngle = bendAngle
        }
    }

    public struct LedgeRest: Equatable, Sendable {
        /// Stands for a resting pointer rather than a ledge.
        public static let pointer = UInt32.max
        public var ledge: UInt32
        /// From the window's (or screen's) left edge, so it stays put as the window moves.
        public var offset: CGFloat
        public var timer: Double
        public var isDown = false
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
        public var perchTilt: Double
        public var wingSpeed: Double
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
        fileprivate var settleBeatsRemaining: Double
        fileprivate var baskPhase: Double
        fileprivate var takeoffTimer: Double
        fileprivate var lastVisitedBlossomID: Int?
        fileprivate var revisitCooldown: Double
        fileprivate var hoverCooldown: Double
        fileprivate var glideCooldown: Double
        fileprivate var scatterHeading: Double?
        fileprivate var wanderTarget: CGPoint
        fileprivate var wanderStepCount: Int
        /// Downstrokes taken so far; each one throws a small sideways kick (erratic flutter).
        fileprivate var strokeCount: Int
        fileprivate var pattern = FlightPattern.meadowSwoop
        fileprivate var orbit = 1.0
        fileprivate var roaming = CompanionRoaming()
        /// A spot on a window top or floor it is heading for or sitting on.
        public fileprivate(set) var rest: LedgeRest?
        fileprivate var restCooldown = 7.0
        fileprivate var thrown = 0.0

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
            self.perchTilt = 0
            self.wingSpeed = 0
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
            self.settleBeatsRemaining = 0
            self.baskPhase = 0
            self.takeoffTimer = 0
            self.lastVisitedBlossomID = nil
            self.revisitCooldown = 0
            self.hoverCooldown = 4.5 + Double(abs(Int(wingPhase * 10)) % 5)
            self.glideCooldown = 0.85 + Double(abs(Int(wanderPhase * 10)) % 8) * 0.1
            self.scatterHeading = nil
            self.wanderTarget = wanderTarget ?? CGPoint(x: position.x + cos(angle) * 260, y: position.y + sin(angle) * 180)
            self.wanderStepCount = wanderStepCount
            self.strokeCount = 0
        }
    }

    public private(set) var bounds: CGSize
    private var world: CompanionWorld
    public let flightPattern: FlightPattern
    public let orbitDirection: Double
    public private(set) var butterflies: [Butterfly]
    public private(set) var blossoms: [Blossom]
    public private(set) var ripples: [CompanionRipple]
    public private(set) var particles: [CompanionParticle]
    public var hold: CompanionHold?
    private var nextBlossomID: Int = 1
    /// Breeze clock and per-monitor phases (base direction, veer, gust timing).
    private var breezeTime: Double = 0
    private var breezePhases: [Double] = [0, 0, 0]

    /// Steady breeze and gust peak (points/s); gust fronts sweep across the screen at `gustFrontSpeed`.
    static let baseBreeze = 6.0
    static let gustPeak = 42.0
    static let gustFrontSpeed = 220.0
    static let gustPeriod = 7.5

    public init(bounds: CGSize, monitorIndex: Int = 0, seed: UInt64 = 0, variant: Int? = nil) {
        let safe = CGSize(width: max(bounds.width, 320), height: max(bounds.height, 240))
        self.bounds = safe
        self.world = CompanionWorld(bounds: safe)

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
        var chosenSpecies = quartets[abs(variant ?? slot) % quartets.count]
        if slot >= 3 && variant == nil {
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
        self.breezePhases = [
            rng.nextDouble(in: 0...(2.0 * .pi)),
            rng.nextDouble(in: 0...(2.0 * .pi)),
            rng.nextDouble(in: 0...(2.0 * .pi)),
        ]
        for i in butterflies.indices {
            butterflies[i].pattern = flightPattern
            butterflies[i].orbit = orbitDirection
            butterflies[i].roaming = CompanionRoaming(number: slot * 4 + i)
            butterflies[i].restCooldown = 7 + Double(i) * 3
        }
    }

    public var creaturePositions: [CGPoint] { butterflies.map(\.position) }

    public mutating func translate(by offset: CGPoint) {
        for i in butterflies.indices {
            butterflies[i].position.shift(by: offset)
            butterflies[i].wanderTarget.shift(by: offset)
        }
    }

    /// Takes in another screen's butterflies, to share one meadow.
    public mutating func absorb(_ other: ButterflyCompanion) {
        butterflies += other.butterflies
    }

    /// Breeze (points/s) at `point`: a steady draught that veers slowly, plus sharp periodic gusts
    /// whose front travels downwind, so flowers upwind sway before those downwind.
    func windVelocity(at point: CGPoint) -> CGPoint {
        let heading = breezePhases[0] + sin(breezeTime * 0.035 + breezePhases[1]) * 0.9
        let dirX = cos(heading)
        let dirY = sin(heading)
        let along = point.x * dirX + point.y * dirY
        let tau = breezeTime - along / Self.gustFrontSpeed
        let wave = 0.5 + 0.5 * sin(tau * 2.0 * .pi / Self.gustPeriod + breezePhases[2])
        let gust = pow(wave, 6)
        let flutter = sin(tau * 3.1 + breezePhases[1]) * 2.0
        let speed = Self.baseBreeze + Self.gustPeak * gust + flutter
        // The weather's wind on top, as much of it as such light wings can still fly in
        let weather = world.wind.velocity(at: point)
        return CGPoint(x: dirX * speed + weather.x * 0.25, y: dirY * speed + weather.y * 0.25)
    }

    public mutating func handleClick(at point: CGPoint, settings: InteractiveWallpaper) {
        handleClick(at: point, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func step(dt: Double, settings: InteractiveWallpaper) {
        step(dt: dt, world: CompanionWorld(bounds: bounds), settings: settings)
    }

    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let scale = CompanionMath.scaleFactor(for: settings.size)
        let hitRadius = 44 * scale
        var scatteredAny = false

        for i in butterflies.indices {
            let dist = hypot(point.x - butterflies[i].position.x, point.y - butterflies[i].position.y)
            if dist <= hitRadius {
                scatter(i, from: point)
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
                position: clampToSafeArea(point),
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
                        butterflies[idx].perchTilt = 0
                        butterflies[idx].baskPhase = 0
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

    /// Sends a butterfly off whatever it sits on and away from `point`.
    private mutating func scatter(_ i: Int, from point: CGPoint) {
        if let bid = butterflies[i].perchBlossomID ?? butterflies[i].claimedBlossomID {
            if butterflies[i].perchBlossomID == bid,
               let bIdx = blossoms.firstIndex(where: { $0.id == bid }) {
                blossoms[bIdx].recoilVelocity += 3.0
            }
            butterflies[i].lastVisitedBlossomID = bid
            butterflies[i].revisitCooldown = 2.5
        }
        butterflies[i].scatterTimer = 0.90
        butterflies[i].rest = nil
        butterflies[i].restCooldown = 12
        butterflies[i].glideTimer = 0
        butterflies[i].perchTimer = 0
        butterflies[i].perchBlossomID = nil
        butterflies[i].claimedBlossomID = nil
        butterflies[i].takeoffTimer = 0
        butterflies[i].sippingPulse = 0
        butterflies[i].perchTilt = 0
        butterflies[i].wingSpeed = 1.0
        butterflies[i].settleBeatsRemaining = 0
        butterflies[i].baskPhase = 0
        butterflies[i].perchActivity = .settling
        let away = atan2(butterflies[i].position.y - point.y, butterflies[i].position.x - point.x)
        butterflies[i].scatterHeading = away + (i % 2 == 0 ? 0.45 : -0.45)
        butterflies[i].angularVelocity += (i % 2 == 0 ? 2.4 : -2.4)
    }

    public func grabbable(at point: CGPoint, scale: Double) -> Int? {
        butterflies.indices.first {
            hypot(point.x - butterflies[$0].position.x, point.y - butterflies[$0].position.y) <= 44 * scale
        }
    }

    public mutating func release(velocity: CGPoint) {
        guard let held = hold?.index, butterflies.indices.contains(held) else { return }
        hold = nil
        butterflies[held].velocity = CompanionHold.clamped(velocity)
        butterflies[held].thrown = 0.8
    }

    /// The held or thrown butterfly: carried by the hand, then tumbling until its wings catch it.
    private mutating func tossed(_ i: Int, dt: Double) -> Bool {
        var butterfly = butterflies[i]
        if let hold, hold.index == i {
            // Taking it off a flower or a ledge
            butterfly.perchTimer = 0
            butterfly.perchBlossomID = nil
            butterfly.claimedBlossomID = nil
            butterfly.rest = nil
            butterfly.restCooldown = 10
            butterfly.perchTilt = 0
            hold.follow(&butterfly.position, &butterfly.velocity, dt: dt)
        } else if butterfly.thrown > 0 {
            butterfly.thrown = max(0, butterfly.thrown - dt)
            let keep = exp(-2.2 * dt)
            butterfly.velocity = CGPoint(x: butterfly.velocity.x * keep, y: butterfly.velocity.y * keep)
            let start = butterfly.position
            butterfly.position.x += butterfly.velocity.x * dt
            butterfly.position.y += butterfly.velocity.y * dt
            _ = world.bounce(&butterfly.position, &butterfly.velocity, from: start, radius: 16, restitution: 0.4)
            let kept = clampToSafeArea(butterfly.position)
            if kept.x != butterfly.position.x { butterfly.velocity.x *= -0.5 }
            if kept.y != butterfly.position.y { butterfly.velocity.y *= -0.5 }
            butterfly.position = kept
        } else {
            return false
        }
        let speed = hypot(butterfly.velocity.x, butterfly.velocity.y)
        if speed > 40 { butterfly.angle = atan2(butterfly.velocity.y, butterfly.velocity.x) }
        butterfly.speed = min(speed, butterfly.baseSpeed * 2)
        butterfly.wingPhase += dt * 44
        butterfly.wingOpenness = 0.56 + 0.42 * sin(butterfly.wingPhase)
        butterfly.hindWingOpenness = 0.56 + 0.42 * sin(butterfly.wingPhase - 0.26)
        butterfly.wingSpeed = abs(cos(butterfly.wingPhase))
        butterflies[i] = butterfly
        return true
    }

    public func bodies(scale: Double) -> [CompanionBody] {
        butterflies.indices.map {
            CompanionBody(number: $0, position: butterflies[$0].position, velocity: butterflies[$0].velocity,
                          radius: 10 * scale, mass: 0.15)
        }
    }

    public mutating func bump(_ number: Int, by change: CGPoint, scale: Double) {
        guard butterflies.indices.contains(number), hold?.index != number, butterflies[number].scatterTimer == 0,
              hypot(change.x, change.y) > 30 else { return }
        scatter(number, from: CGPoint(x: butterflies[number].position.x - change.x,
                                      y: butterflies[number].position.y - change.y))
    }

    public mutating func step(dt rawDt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        self.world = world
        let dt = min(max(rawDt, 0), 0.05)
        guard dt > 0 else { return }

        let scale = CompanionMath.scaleFactor(for: settings.size)
        let energy = min(1.5, max(0.4, settings.strength))
        breezeTime += dt

        // 1. Advance blossoms: static natural orientation + damped spring recoil/sway
        for i in blossoms.indices {
            blossoms[i].age += dt

            let recoilAcc = -44.0 * blossoms[i].recoil - 8.0 * blossoms[i].recoilVelocity
            blossoms[i].recoilVelocity += recoilAcc * dt
            blossoms[i].recoil += blossoms[i].recoilVelocity * dt
            blossoms[i].recoil = min(1.0, max(-0.30, blossoms[i].recoil))

            // Crosswind bends the stem; gust onsets set the flower nodding on its spring
            let wind = windVelocity(at: blossoms[i].position)
            let swayAcc = -26.0 * blossoms[i].swayAngle - 5.8 * blossoms[i].swayVelocity + 0.065 * wind.x
            blossoms[i].swayVelocity += swayAcc * dt
            blossoms[i].swayAngle += blossoms[i].swayVelocity * dt
            blossoms[i].swayAngle = min(0.28, max(-0.28, blossoms[i].swayAngle))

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
        for i in butterflies.indices {
            guard (hold?.index == i || !world.isFrozen(butterflies[i].position)) else { continue }
            let region = world.region(of: butterflies[i].position)
            let center = CGPoint(x: region.midX, y: region.midY)
            let minDim = min(region.width, region.height)
            butterflies[i].wanderPhase += dt
            butterflies[i].sparkleTimer += dt
            if tossed(i, dt: dt) { continue }
            if let pointer = world.pointer, pointer.speed > 700, butterflies[i].scatterTimer == 0,
               pointer.distance(to: butterflies[i].position) < 90 * scale {
                scatter(i, from: pointer.position)
            }

            // 5. On-flower perch physics: settling -> sipping -> basking -> stepping -> preparingTakeoff
            if butterflies[i].perchTimer > 0,
               let bid = butterflies[i].perchBlossomID,
               let bIdx = blossoms.firstIndex(where: { $0.id == bid }) {
                butterflies[i].perchTimer = max(0, butterflies[i].perchTimer - dt)
                butterflies[i].perchElapsed += dt
                butterflies[i].perchActivityTimer = max(0, butterflies[i].perchActivityTimer - dt)
                butterflies[i].perchPollenTimer = max(0, butterflies[i].perchPollenTimer - dt)
                butterflies[i].settleBeatsRemaining = max(0, butterflies[i].settleBeatsRemaining - dt * 4.5)

                butterflies[i].speed *= exp(-11.0 * dt)
                butterflies[i].velocity.x *= exp(-11.0 * dt)
                butterflies[i].velocity.y *= exp(-11.0 * dt)
                butterflies[i].angularVelocity *= exp(-11.0 * dt)
                butterflies[i].bankAngle += (0.0 - butterflies[i].bankAngle) * min(1, dt * 8)
                butterflies[i].altitude += (0.0 - butterflies[i].altitude) * min(1, dt * 10)
                butterflies[i].wingSpeed = 0

                // Transitions between perched activities
                if butterflies[i].perchTimer <= 0.38 {
                    butterflies[i].perchActivity = .preparingTakeoff
                } else if butterflies[i].perchActivityTimer <= 0 {
                    switch butterflies[i].perchActivity {
                    case .settling:
                        butterflies[i].perchActivity = .sipping
                        butterflies[i].perchActivityTimer = 1.25 + Double((i + bid) % 4) * 0.12
                        butterflies[i].perchStageIndex = 1
                    case .sipping:
                        if butterflies[i].perchStageIndex == 1 || (butterflies[i].perchStageIndex % 2 == 1) {
                            butterflies[i].perchActivity = .basking
                            butterflies[i].baskPhase = 0
                            butterflies[i].perchActivityTimer = 1.35 + Double((i * 3 + bid) % 4) * 0.1
                        } else {
                            let stepDir: Double = ((i + butterflies[i].perchStageIndex) % 2 == 0) ? 1.0 : -1.0
                            let deltaOrbit = stepDir * (0.58 + 0.25 * (0.5 + 0.5 * sin(butterflies[i].wanderPhase)))
                            butterflies[i].perchTargetOrbitAngle = butterflies[i].perchOrbitAngle + deltaOrbit
                            butterflies[i].perchActivity = .stepping
                            butterflies[i].perchActivityTimer = 0.68
                            blossoms[bIdx].recoilVelocity += 1.45
                            blossoms[bIdx].swayVelocity += stepDir * 0.78
                            blossoms[bIdx].bendAngle = butterflies[i].perchOrbitAngle
                        }
                        butterflies[i].perchStageIndex += 1
                    case .basking:
                        let stepDir: Double = ((i + butterflies[i].perchStageIndex) % 2 == 0) ? 1.0 : -1.0
                        let deltaOrbit = stepDir * (0.62 + 0.24 * (0.5 + 0.5 * cos(butterflies[i].wanderPhase)))
                        butterflies[i].perchTargetOrbitAngle = butterflies[i].perchOrbitAngle + deltaOrbit
                        butterflies[i].perchActivity = .stepping
                        butterflies[i].perchActivityTimer = 0.68
                        butterflies[i].perchStageIndex += 1
                        blossoms[bIdx].recoilVelocity += 1.45
                        blossoms[bIdx].swayVelocity += stepDir * 0.78
                        blossoms[bIdx].bendAngle = butterflies[i].perchOrbitAngle
                    case .stepping:
                        butterflies[i].perchActivity = .sipping
                        butterflies[i].perchActivityTimer = 1.15 + Double((i + bid) % 3) * 0.14
                        butterflies[i].perchStageIndex += 1
                        blossoms[bIdx].bendAngle = butterflies[i].perchOrbitAngle
                        particles.append(CompanionParticle(
                            position: blossoms[bIdx].position,
                            velocity: CGPoint(x: cos(butterflies[i].perchOrbitAngle) * 16 * scale, y: -14 * scale),
                            age: 0, duration: 0.70, size: 5.5 * scale, kind: .sparkle
                        ))
                    case .preparingTakeoff:
                        break
                    }
                }

                // Activity-specific kinematics: real stillness, 3/4 ventral tilt, slow sunlit basking & 2-step petal walks
                let breezeSway = sin(blossoms[bIdx].age * 1.15 + Double(blossoms[bIdx].id) * 1.7) * 0.032
                let tiltSide: Double = (i % 2 == 0) ? 1.0 : -1.0
                var targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + breezeSway + .pi
                var targetFore = 0.20
                var targetHind = 0.23
                var wingRate = 6.0
                var targetTilt = 0.0
                var radialOffset = 0.0

                switch butterflies[i].perchActivity {
                case .settling:
                    // 1-2 quick diminishing touchdown balance beats, then fold smoothly upright
                    let beatEnv = min(1.0, butterflies[i].settleBeatsRemaining) * exp(-4.8 * butterflies[i].perchElapsed)
                    let settleWave = max(0.0, sin(butterflies[i].perchElapsed * 24.0))
                    targetFore = 0.21 + 0.34 * beatEnv * settleWave
                    targetHind = 0.24 + 0.30 * beatEnv * settleWave
                    wingRate = 11.0
                    targetTilt = tiltSide * 0.50
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .sipping:
                    // Genuine poised stillness showing ventral markings, with slow breathing & deliberate nectar sip dips
                    let breath = 0.5 + 0.5 * sin(butterflies[i].perchElapsed * 1.6)
                    targetFore = 0.18 + 0.045 * breath
                    targetHind = 0.21 + 0.045 * breath
                    wingRate = 4.2
                    targetTilt = tiltSide * 0.58
                    let rawSip = 0.5 + 0.5 * sin(butterflies[i].perchElapsed * 4.2)
                    let sipHold = rawSip * rawSip * (3.0 - 2.0 * rawSip)
                    butterflies[i].sippingPulse += (sipHold - butterflies[i].sippingPulse) * min(1, dt * 7)
                    if butterflies[i].perchPollenTimer <= 0 {
                        butterflies[i].perchPollenTimer = 1.15
                        let pollenAng = butterflies[i].perchOrbitAngle + .pi * 0.35
                        particles.append(CompanionParticle(
                            position: blossoms[bIdx].position,
                            velocity: CGPoint(x: cos(pollenAng) * 14 * scale, y: -16 * scale),
                            age: 0, duration: 0.72, size: 5.5 * scale, kind: .sparkle
                        ))
                    }

                case .basking:
                    // Smooth eased dorsal wing opening into calm sunlit basking hold, plus one slow warm breathe
                    butterflies[i].baskPhase += dt
                    let tOpen = min(1.0, max(0.0, butterflies[i].baskPhase / 0.55))
                    let openEase = tOpen * tOpen * (3.0 - 2.0 * tOpen)
                    let breatheDip = butterflies[i].baskPhase > 0.78
                        ? 0.14 * max(0.0, sin((butterflies[i].baskPhase - 0.78) * 5.2))
                        : 0.0
                    targetFore = 0.20 + 0.75 * openEase - breatheDip + 0.02 * sin(butterflies[i].baskPhase * 2.4)
                    targetHind = 0.23 + 0.69 * openEase - breatheDip * 0.8 + 0.02 * sin(butterflies[i].baskPhase * 2.4 - 0.25)
                    wingRate = 4.4
                    targetTilt = 0.0
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .stepping:
                    // Discrete 2-step micro-walk along petal rim with 1 crisp balancing half-flap
                    let orbitDiff = atan2(
                        sin(butterflies[i].perchTargetOrbitAngle - butterflies[i].perchOrbitAngle),
                        cos(butterflies[i].perchTargetOrbitAngle - butterflies[i].perchOrbitAngle)
                    )
                    let u = min(1.0, max(0.0, (0.68 - butterflies[i].perchActivityTimer) / 0.68))
                    let stepPulse = 1.0 - 0.80 * cos(4.0 * .pi * u)
                    let remTime = max(0.02, butterflies[i].perchActivityTimer)
                    let stepAdvance = min(1.0, (dt / remTime) * stepPulse)
                    butterflies[i].perchOrbitAngle += orbitDiff * stepAdvance
                    blossoms[bIdx].bendAngle = butterflies[i].perchOrbitAngle
                    radialOffset = sin(u * .pi) * 2.2 * scale
                    let tangentBias = min(0.75, max(-0.75, orbitDiff * 1.15))
                    targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + breezeSway + .pi + tangentBias
                    let balanceFlap = sin(u * .pi)
                    targetFore = 0.24 + 0.44 * balanceFlap
                    targetHind = 0.27 + 0.38 * balanceFlap
                    wingRate = 9.0
                    targetTilt = tiltSide * 0.25
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 8)

                case .preparingTakeoff:
                    let turnOut = (butterflies[i].turnBias >= 0 ? 1.18 : -1.18)
                    targetHeading = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + breezeSway + .pi + turnOut
                    targetFore = 0.18
                    targetHind = 0.21
                    wingRate = 9.5
                    targetTilt = 0.0
                    butterflies[i].sippingPulse += (0.0 - butterflies[i].sippingPulse) * min(1, dt * 10)
                }

                // Strong gusts: fold the wings up to cut drag and hold on
                let perchWind = windVelocity(at: blossoms[bIdx].position)
                let gustFold = min(0.14, max(0, hypot(perchWind.x, perchWind.y) - 18) * 0.005)
                targetFore = max(0.14, targetFore - gustFold)
                targetHind = max(0.14, targetHind - gustFold * 0.9)

                butterflies[i].perchTilt += (targetTilt - butterflies[i].perchTilt) * min(1, dt * 5.2)
                butterflies[i].perchTilt = min(1.0, max(-1.0, butterflies[i].perchTilt))

                butterflies[i].wingOpenness += (targetFore - butterflies[i].wingOpenness) * min(1, dt * wingRate)
                butterflies[i].hindWingOpenness += (targetHind - butterflies[i].hindWingOpenness) * min(1, dt * max(2.8, wingRate * 0.85))

                let headingErr = atan2(sin(targetHeading - butterflies[i].angle), cos(targetHeading - butterflies[i].angle))
                butterflies[i].angle += headingErr * min(1, dt * 5.0)

                let effOrbit = butterflies[i].perchOrbitAngle + blossoms[bIdx].swayAngle + breezeSway
                let perchR = max(14.0 * scale, butterflies[i].perchRadius + radialOffset - butterflies[i].sippingPulse * 2.4 * scale)
                let target = CGPoint(
                    x: blossoms[bIdx].position.x + cos(effOrbit) * perchR,
                    y: blossoms[bIdx].position.y + sin(effOrbit) * perchR
                )
                butterflies[i].position.x += (target.x - butterflies[i].position.x) * min(1, dt * 13)
                butterflies[i].position.y += (target.y - butterflies[i].position.y) * min(1, dt * 13)
                butterflies[i].verticalBob = min(8.0, max(-8.0, blossoms[bIdx].recoil * 2.4 * scale))

                // Smooth buoyant liftoff once perch completes
                if butterflies[i].perchTimer == 0 {
                    blossoms[bIdx].recoilVelocity += 3.4
                    blossoms[bIdx].swayVelocity -= (butterflies[i].turnBias >= 0 ? 1.0 : -1.0) * 1.15
                    butterflies[i].lastVisitedBlossomID = bid
                    butterflies[i].revisitCooldown = 5.5
                    butterflies[i].perchBlossomID = nil
                    butterflies[i].claimedBlossomID = nil
                    butterflies[i].takeoffTimer = 0.60
                    butterflies[i].perchActivity = .settling
                    butterflies[i].sippingPulse = 0
                    butterflies[i].perchTilt = 0
                    butterflies[i].baskPhase = 0
                    butterflies[i].hoverCooldown = 6.0
                    butterflies[i].glideCooldown = 1.1
                    butterflies[i].wingPhase = 0.0
                    let launchSpeed = butterflies[i].baseSpeed * 0.78 * energy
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

            if world.isSolid || world.pointer != nil || butterflies[i].rest != nil,
               restOnLedge(i, dt: dt, scale: scale) { continue }

            butterflies[i].perchTilt += (0.0 - butterflies[i].perchTilt) * min(1, dt * 10)

            var desiredAngle = butterflies[i].angle
            var targetSpeed = butterflies[i].baseSpeed * energy
            var torqueGain = 9.0 * energy
            var maxOmega = 2.05 * energy
            var approachingBlossom = false

            if butterflies[i].scatterTimer > 0 {
                butterflies[i].scatterTimer = max(0, butterflies[i].scatterTimer - dt)
                if butterflies[i].scatterTimer == 0 {
                    butterflies[i].scatterHeading = nil
                }
                let spiralTurn = butterflies[i].orbit * (1.4 + Double(i % 2) * 0.5) * dt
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
                let landingRadius = 21.5 * scale
                let target = CGPoint(
                    x: blossom.position.x + cos(approachAngle) * landingRadius,
                    y: blossom.position.y + sin(approachAngle) * landingRadius
                )
                let dx = target.x - butterflies[i].position.x
                let dy = target.y - butterflies[i].position.y
                let dist = hypot(dx, dy)
                if dist <= 11 * scale {
                    let orbitAng = atan2(butterflies[i].position.y - blossom.position.y,
                                         butterflies[i].position.x - blossom.position.x)
                    let landR = min(24.5 * scale, max(18.5 * scale,
                                    hypot(butterflies[i].position.x - blossom.position.x,
                                          butterflies[i].position.y - blossom.position.y)))
                    butterflies[i].perchTimer = 4.4 + Double((i * 11 + blossom.id * 7) % 15) * 0.1
                    butterflies[i].perchBlossomID = blossom.id
                    butterflies[i].claimedBlossomID = blossom.id
                    butterflies[i].perchElapsed = 0
                    butterflies[i].perchActivity = .settling
                    butterflies[i].perchActivityTimer = 0.44
                    butterflies[i].perchOrbitAngle = orbitAng
                    butterflies[i].perchTargetOrbitAngle = orbitAng
                    butterflies[i].perchRadius = landR
                    butterflies[i].perchPollenTimer = 0.65
                    butterflies[i].perchStageIndex = 0
                    butterflies[i].settleBeatsRemaining = 2.0
                    butterflies[i].baskPhase = 0
                    butterflies[i].perchTilt = 0
                    butterflies[i].wingSpeed = 0
                    butterflies[i].sippingPulse = 0
                    butterflies[i].glideTimer = 0
                    // Touchdown momentum: the inward part presses the flower down, the tangential
                    // part sets it swaying
                    let rimX = cos(orbitAng)
                    let rimY = sin(orbitAng)
                    let vIn = -(butterflies[i].velocity.x * rimX + butterflies[i].velocity.y * rimY)
                    let vTan = -butterflies[i].velocity.x * rimY + butterflies[i].velocity.y * rimX
                    blossoms[bIdx].recoilVelocity += 2.6 + max(0, vIn) * 0.035
                    blossoms[bIdx].swayVelocity += min(1.8, max(-1.8, vTan * 0.03))
                        + (butterflies[i].turnBias >= 0 ? 1.0 : -1.0) * 0.45
                    blossoms[bIdx].bendAngle = orbitAng
                    blossoms[bIdx].isOccupied = true
                    for p in 0..<3 {
                        let ang = Double(p) * (2.0 * .pi / 3.0) + butterflies[i].angle
                        particles.append(CompanionParticle(
                            position: blossom.position,
                            velocity: CGPoint(x: cos(ang) * 20 * scale, y: -16 * scale),
                            age: 0, duration: 0.78, size: 6.0 * scale, kind: p == 0 ? .petal : .sparkle
                        ))
                    }
                    continue
                }
                approachingBlossom = dist <= 95 * scale
                let inwardFace = atan2(blossom.position.y - butterflies[i].position.y,
                                       blossom.position.x - butterflies[i].position.x)
                let pathAngle = atan2(dy, dx)
                if approachingBlossom {
                    let decel = pow(min(1.0, max(0.14, dist / (95.0 * scale))), 0.82)
                    targetSpeed = butterflies[i].baseSpeed * 1.25 * decel * energy
                    let alignWeight = dist <= 32 * scale ? (1.0 - dist / (32.0 * scale)) * 0.65 : 0.0
                    desiredAngle = CompanionMath.blendAngle(pathAngle, inwardFace, weight: alignWeight)
                    butterflies[i].glideTimer = 0
                    butterflies[i].altitude += (0.03 - butterflies[i].altitude) * min(1, dt * 5.0)
                    butterflies[i].verticalBob += (0.0 - butterflies[i].verticalBob) * min(1, dt * 7.0)
                    torqueGain = 14.0 * energy
                    maxOmega = 2.6 * energy
                } else {
                    desiredAngle = pathAngle + sin(butterflies[i].wanderPhase * 2.2) * 0.18
                    targetSpeed = butterflies[i].baseSpeed * 1.45 * energy
                    torqueGain = 11.0 * energy
                    maxOmega = 2.1 * energy
                }
            } else {
                let paperyFlutter = sin(butterflies[i].wanderPhase * 3.1 + Double(i) * 1.9) * 0.16
                    + sin(butterflies[i].wanderPhase * 5.7 + Double(i) * 2.7) * 0.07
                switch butterflies[i].pattern {
                case .meadowSwoop:
                    keepWaypoint(of: i, in: region)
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
                    let sway = sin(butterflies[i].wanderPhase * 0.9 + Double(i)) * 0.30
                    desiredAngle = atan2(dy, dx) + sway + paperyFlutter
                case .spiralDance:
                    let dx = butterflies[i].position.x - center.x
                    let dy = butterflies[i].position.y - center.y
                    let radial = atan2(dy, dx)
                    let dist = max(1.0, hypot(dx, dy))
                    let targetR = minDim * (0.31 + 0.05 * sin(butterflies[i].wanderPhase * 0.45 + Double(i)))
                    let tangent = radial + butterflies[i].orbit * (.pi * 0.5)
                    let pull = min(0.55, max(-0.35, (dist - targetR) / max(1, minDim * 0.38)))
                    let radialTarget = pull >= 0 ? radial + .pi : radial
                    desiredAngle = CompanionMath.blendAngle(tangent, radialTarget, weight: abs(pull))
                        + sin(butterflies[i].wanderPhase * 1.1) * 0.18 + paperyFlutter
                case .breezeDrift:
                    // Wide cross-monitor gliding sweeps riding a slowly shifting thermal current
                    let breezeHeading = sin(butterflies[i].wanderPhase * 0.14 + Double(i) * 0.4) * .pi * 0.85 * butterflies[i].orbit
                    let wave = sin(butterflies[i].wanderPhase * butterflies[i].wanderFreqA + Double(i)) * 0.36
                    desiredAngle = breezeHeading + wave + paperyFlutter
                    targetSpeed = butterflies[i].baseSpeed * (0.85 + 0.25 * sin(butterflies[i].wanderPhase * 0.45)) * energy
                case .gardenWeave:
                    keepWaypoint(of: i, in: region)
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
                        targetSpeed *= 0.55
                    }
                    let weave = sin(butterflies[i].wanderPhase * 0.85 + Double(i)) * 0.38
                    desiredAngle = atan2(dy, dx) + weave + paperyFlutter
                }
            }

            // Now and then a free butterfly wanders over to another screen
            if butterflies[i].claimedBlossomID == nil && butterflies[i].scatterTimer == 0
                && butterflies[i].takeoffTimer == 0,
               let waypoint = butterflies[i].roaming.update(dt: dt, position: butterflies[i].position, world: world) {
                desiredAngle = atan2(waypoint.y - butterflies[i].position.y, waypoint.x - butterflies[i].position.x)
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
            let claimedElsewhere = blossoms.contains {
                $0.id == butterflies[i].claimedBlossomID && !region.contains($0.position)
            }
            let ahead = CGPoint(x: pos.x + butterflies[i].velocity.x * 0.35, y: pos.y + butterflies[i].velocity.y * 0.35)
            let pressure = world.edgePressure(
                at: ahead, in: region, marginX: max(85, region.width * 0.18), marginY: max(85, region.height * 0.18),
                crossing: butterflies[i].roaming.isTravelling || claimedElsewhere || butterflies[i].scatterTimer > 0)
            let edgeFactor = min(1.0, hypot(pressure.x, pressure.y))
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

            // Coordinated turn: bank follows lateral acceleration (speed x yaw rate), not yaw rate alone
            let lateralAccel = butterflies[i].speed * butterflies[i].angularVelocity
            let rawBank = min(1.0, max(-1.0, lateralAccel / (150.0 * max(0.5, scale))))
            let targetBank = approachingBlossom ? rawBank * 0.25 : rawBank
            butterflies[i].bankAngle += (targetBank - butterflies[i].bankAngle) * min(1, dt * 7)

            // Intermittent buoyant glides vs. crisp 5.5-7.5 Hz burst wingbeats
            if butterflies[i].scatterTimer <= 0 && !approachingBlossom && butterflies[i].claimedBlossomID == nil && butterflies[i].takeoffTimer <= 0 {
                if butterflies[i].glideTimer > 0 {
                    butterflies[i].glideTimer = max(0, butterflies[i].glideTimer - dt)
                } else {
                    butterflies[i].glideCooldown -= dt
                    if butterflies[i].glideCooldown <= 0 {
                        let baseGlide = (butterflies[i].pattern == .breezeDrift) ? 0.54 : 0.38
                        butterflies[i].glideTimer = baseGlide + 0.22 * (0.5 + 0.5 * sin(butterflies[i].wanderPhase))
                        butterflies[i].glideCooldown = 0.85 + Double((i * 7 + Int(butterflies[i].wanderPhase * 3)) % 9) * 0.09
                    }
                }
            } else if butterflies[i].claimedBlossomID != nil {
                butterflies[i].glideTimer = 0
            }

            let isGliding = butterflies[i].glideTimer > 0 && butterflies[i].scatterTimer <= 0 && !approachingBlossom && butterflies[i].claimedBlossomID == nil && butterflies[i].takeoffTimer <= 0
            if isGliding {
                let targetOpen = 0.90 + 0.04 * sin(butterflies[i].wanderPhase * 3.5)
                butterflies[i].wingOpenness += (targetOpen - butterflies[i].wingOpenness) * min(1, dt * 11)
                butterflies[i].hindWingOpenness += (targetOpen - butterflies[i].hindWingOpenness) * min(1, dt * 11)
                butterflies[i].wingSpeed = 0
                butterflies[i].altitude = min(1.0, max(0.20, butterflies[i].altitude - 0.22 * dt))
                butterflies[i].verticalBob += (2.5 * scale - butterflies[i].verticalBob) * min(1, dt * 4)
                targetSpeed *= 0.86
            } else {
                let speciesRate: Double
                switch butterflies[i].species {
                case .luna, .swallowtail: speciesRate = 30.0
                case .morpho, .monarch: speciesRate = 34.0
                case .glasswing, .amberwing: speciesRate = 38.0
                }
                let baseFlap = approachingBlossom ? 42.0 : (butterflies[i].takeoffTimer > 0 ? 42.0 : speciesRate)
                let flapRate = (butterflies[i].scatterTimer > 0 ? 46.0 : baseFlap) * energy
                let previousWingPhase = butterflies[i].wingPhase
                butterflies[i].wingPhase += dt * flapRate
                // A new downstroke starts each time the phase passes pi/2 (mod 2 pi)
                let beatsBefore = floor((previousWingPhase - .pi * 0.5) / (2.0 * .pi))
                let beatsNow = floor((butterflies[i].wingPhase - .pi * 0.5) / (2.0 * .pi))
                if beatsNow > beatsBefore { butterflies[i].strokeCount &+= 1 }
                let foreWave = sin(butterflies[i].wingPhase) - 0.22 * sin(butterflies[i].wingPhase * 2.0)
                let hindWave = sin(butterflies[i].wingPhase - 0.26) - 0.22 * sin((butterflies[i].wingPhase - 0.26) * 2.0)
                let amp = approachingBlossom ? 0.28 : 0.44
                let centerOpen = approachingBlossom ? 0.64 : 0.56
                let targetFore = min(0.98, max(0.14, centerOpen + amp * foreWave))
                let targetHind = min(0.98, max(0.14, centerOpen + amp * hindWave))
                butterflies[i].wingOpenness += (targetFore - butterflies[i].wingOpenness) * min(1, dt * 24)
                butterflies[i].hindWingOpenness += (targetHind - butterflies[i].hindWingOpenness) * min(1, dt * 24)
                butterflies[i].wingSpeed = abs(cos(butterflies[i].wingPhase))
                let downstroke = max(0.0, -cos(butterflies[i].wingPhase))
                if !approachingBlossom && butterflies[i].takeoffTimer <= 0 {
                    butterflies[i].altitude = min(1.0, max(0.22, butterflies[i].altitude + (downstroke * 0.48 - 0.16) * dt))
                    let targetBob = sin(butterflies[i].wingPhase - 0.5) * 5.2 * scale
                    butterflies[i].verticalBob += (targetBob - butterflies[i].verticalBob) * min(1, dt * 14)
                } else if butterflies[i].takeoffTimer > 0 {
                    let targetBob = sin(butterflies[i].wingPhase - 0.5) * 3.6 * scale
                    butterflies[i].verticalBob += (targetBob - butterflies[i].verticalBob) * min(1, dt * 14)
                }
                targetSpeed *= (0.72 + 0.52 * downstroke)
                // Erratic flutter: every downstroke throws a sideways kick of varying size and side
                if !approachingBlossom && butterflies[i].takeoffTimer <= 0 {
                    let side = Self.flutterSide(stroke: butterflies[i].strokeCount, index: i)
                    let kick = side * downstroke * 520.0 * energy * scale * dt
                    butterflies[i].velocity.x += -sin(butterflies[i].angle) * kick
                    butterflies[i].velocity.y += cos(butterflies[i].angle) * kick
                }
            }

            butterflies[i].speed += (targetSpeed - butterflies[i].speed) * min(1, dt * 6)
            // Airspeed along the heading plus the breeze: light wings drift downwind, but a butterfly
            // lining up to land crabs into the wind to hold its line
            let wind = windVelocity(at: butterflies[i].position)
            let drift = approachingBlossom ? 0.2 : (butterflies[i].scatterTimer > 0 || butterflies[i].takeoffTimer > 0 ? 0.5 : 0.75)
            let desiredVx = cos(butterflies[i].angle) * butterflies[i].speed + wind.x * drift
            let desiredVy = sin(butterflies[i].angle) * butterflies[i].speed + wind.y * drift
            let follow = 1 - exp(-dt * 8)
            butterflies[i].velocity.x += (desiredVx - butterflies[i].velocity.x) * follow
            butterflies[i].velocity.y += (desiredVy - butterflies[i].velocity.y) * follow

            butterflies[i].position.x += butterflies[i].velocity.x * dt
            butterflies[i].position.y += butterflies[i].velocity.y * dt
            butterflies[i].position = clampToSafeArea(butterflies[i].position)
        }

        for i in ripples.indices { ripples[i].age += dt }
        ripples.removeAll { $0.age >= $0.duration }

        for i in particles.indices {
            let wind = windVelocity(at: particles[i].position)
            if particles[i].kind == .petal {
                // Petals are all drag: they ride the breeze and flutter down slowly
                particles[i].advance(dt: dt, drag: 1.8, gravity: 16, flow: wind)
            } else {
                particles[i].advance(dt: dt, gravity: 28)
                particles[i].velocity.x += (wind.x * 0.5 - particles[i].velocity.x) * (1 - exp(-dt * 1.4))
            }
        }
        particles.removeAll { $0.age >= $0.duration }
        pruneLists()
    }

    /// Deterministic side and size, in `-1...1`, of the sideways kick for one downstroke.
    static func flutterSide(stroke: Int, index: Int) -> Double {
        var z = UInt64(bitPattern: Int64(stroke)) &* 0x9E3779B97F4A7C15 ^ UInt64(bitPattern: Int64(index &+ 1)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 31)) &* 0x94D049BB133111EB
        z ^= z >> 29
        let unit = Double(z >> 11) / Double(1 << 53)
        // Mostly alternate sides, with some repeats and a varied magnitude
        let alternate = stroke % 2 == 0 ? 1.0 : -1.0
        return unit < 0.75 ? alternate * (0.45 + 0.55 * unit / 0.75) : -alternate * 0.5
    }

    /// Flies to a free spot on a ledge and sits there a while. True while it is sitting.
    private mutating func restOnLedge(_ i: Int, dt: Double, scale: Double) -> Bool {
        var butterfly = butterflies[i]
        defer { butterflies[i] = butterfly }
        butterfly.restCooldown = max(0, butterfly.restCooldown - dt)
        // A flower or a scare comes first
        guard butterfly.claimedBlossomID == nil, butterfly.scatterTimer == 0, butterfly.takeoffTimer == 0 else {
            butterfly.rest = nil
            return false
        }
        if butterfly.rest == nil, let pointer = world.pointer, pointer.still > 1.5,
           pointer.distance(to: butterfly.position) < 420,
           !butterflies.contains(where: { $0.rest?.ledge == LedgeRest.pointer }) {
            butterfly.rest = LedgeRest(ledge: LedgeRest.pointer, offset: 0, timer: 9)
        }
        if butterfly.rest == nil {
            guard butterfly.restCooldown == 0 else { return false }
            let here = butterfly.position
            func spot(_ ledge: CompanionLedge) -> CGPoint {
                let low = ledge.minX + 24, high = max(low, ledge.maxX - 24)
                return CGPoint(x: min(high, max(low, here.x + CGFloat(i - 2) * 46)), y: ledge.y)
            }
            guard let ledge = world.ledges.filter({ $0.id != 0 })
                .min(by: { hypot(spot($0).x - here.x, spot($0).y - here.y) < hypot(spot($1).x - here.x, spot($1).y - here.y) }),
                  hypot(spot(ledge).x - here.x, spot(ledge).y - here.y) < 620
            else {
                butterfly.restCooldown = 4
                return false
            }
            butterfly.rest = LedgeRest(ledge: ledge.id, offset: spot(ledge).x - ledge.anchor.x,
                                       timer: 5 + Double((i * 7) % 5))
        }
        guard var rest = butterfly.rest else { return false }
        let spot: CGPoint?
        if rest.ledge == LedgeRest.pointer {
            spot = world.pointer.flatMap {
                $0.speed < 120 ? CGPoint(x: $0.position.x, y: $0.position.y - 9 * scale) : nil
            }
        } else {
            spot = world.ledges.first { $0.id == rest.ledge && $0.spans($0.anchor.x + rest.offset) }
                .map { CGPoint(x: $0.anchor.x + rest.offset, y: $0.y - 9 * scale) }
        }
        let distance = spot.map { hypot($0.x - butterfly.position.x, $0.y - butterfly.position.y) } ?? 0
        // The window went, or jumped away from under it, or it has sat long enough
        guard let spot, rest.timer > 0, !(rest.isDown && distance > 40) else {
            butterfly.rest = nil
            butterfly.restCooldown = 14 + Double(i) * 3
            if rest.isDown {
                butterfly.takeoffTimer = 0.6
                butterfly.speed = butterfly.baseSpeed * 0.8
                butterfly.velocity = CGPoint(x: cos(butterfly.angle) * butterfly.speed, y: -butterfly.speed)
            }
            return false
        }
        if !rest.isDown && distance > 12 * scale {
            // Fly there, easing off on the way in
            let wish = atan2(spot.y - butterfly.position.y, spot.x - butterfly.position.x)
            let turn = atan2(sin(wish - butterfly.angle), cos(wish - butterfly.angle))
            butterfly.angle += turn * min(1, dt * 6)
            butterfly.speed = butterfly.baseSpeed * 1.3 * min(1, max(0.2, distance / (120 * scale)))
            butterfly.velocity = CGPoint(x: cos(butterfly.angle) * butterfly.speed, y: sin(butterfly.angle) * butterfly.speed)
            butterfly.position.x += butterfly.velocity.x * dt
            butterfly.position.y += butterfly.velocity.y * dt
            butterfly.wingPhase += dt * 36
            butterfly.wingOpenness = 0.56 + 0.4 * sin(butterfly.wingPhase)
            butterfly.hindWingOpenness = 0.56 + 0.4 * sin(butterfly.wingPhase - 0.26)
            rest.timer -= dt * 0.25
            butterfly.rest = rest
            return true
        }
        rest.isDown = true
        rest.timer -= dt
        butterfly.rest = rest
        butterfly.position.x += (spot.x - butterfly.position.x) * min(1, dt * 14)
        butterfly.position.y += (spot.y - butterfly.position.y) * min(1, dt * 14)
        butterfly.velocity = .zero
        butterfly.speed = 0
        butterfly.angularVelocity = 0
        butterfly.wingSpeed = 0
        butterfly.altitude *= exp(-dt * 10)
        butterfly.verticalBob *= exp(-dt * 10)
        butterfly.bankAngle *= exp(-dt * 8)
        butterfly.angle += atan2(sin(-.pi / 2 - butterfly.angle), cos(-.pi / 2 - butterfly.angle)) * min(1, dt * 5)
        // Wings open and close slowly in the sun
        let open = 0.5 + 0.34 * sin(rest.timer * 1.7)
        butterfly.wingOpenness += (open - butterfly.wingOpenness) * min(1, dt * 5)
        butterfly.hindWingOpenness += (open - butterfly.hindWingOpenness) * min(1, dt * 4)
        return true
    }

    /// A waypoint left behind on another screen is swapped for one on this screen.
    private mutating func keepWaypoint(of i: Int, in region: CGRect) {
        guard !region.contains(butterflies[i].wanderTarget) else { return }
        butterflies[i].wanderStepCount += 1
        butterflies[i].wanderTarget = nextWaypoint(from: butterflies[i].position,
                                                   step: butterflies[i].wanderStepCount, index: i)
    }

    private func nextWaypoint(from current: CGPoint, step: Int, index: Int) -> CGPoint {
        let angle = Double(step) * 2.39996 + Double(index) * 1.57
        let region = world.region(of: current)
        let rx = max(140.0, region.width * 0.34)
        let ry = max(110.0, region.height * 0.30)
        let candidate = CGPoint(
            x: region.midX + cos(angle) * rx,
            y: region.midY + sin(angle * 1.15) * ry
        )
        return clampToSafeArea(candidate)
    }

    private func clampToSafeArea(_ point: CGPoint) -> CGPoint {
        world.confine(point) { screen in
            let y = min(60, screen.height * 0.13)
            return .init(x: min(55, screen.width * 0.12), top: y, bottom: y)
        }
    }

    private mutating func pruneLists() {
        if ripples.count > 16 { ripples.removeFirst(ripples.count - 16) }
        if particles.count > 56 { particles.removeFirst(particles.count - 56) }
    }
}
