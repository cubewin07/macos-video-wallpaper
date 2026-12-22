import CoreGraphics
import Testing
@testable import WallpaperCore

@Suite struct CompanionPointerTests {
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    static func population(_ style: InteractiveWallpaper.Style) -> CompanionPopulation {
        CompanionPopulation(style: style, homes: [.init(frame: screen, slot: 0, seed: 3)])
    }

    static func positions(_ population: CompanionPopulation) -> [CGPoint] {
        population.foxes.map(\.position) + population.dragons.map(\.position)
            + (population.koi?.creaturePositions ?? []) + (population.jellyfish?.creaturePositions ?? [])
            + (population.butterflies?.creaturePositions ?? [])
    }

    /// The point where the first creature can be picked up.
    static func handle(_ population: CompanionPopulation) -> CGPoint {
        let first = positions(population)[0]
        return population.foxes.isEmpty ? first : CGPoint(x: first.x, y: first.y - 12)
    }

    static func run(_ population: inout CompanionPopulation, _ world: CompanionWorld,
                    _ settings: InteractiveWallpaper, seconds: Double) {
        for _ in 0..<Int(seconds * 120) { population.step(dt: 1.0 / 120, world: world, settings: settings) }
    }

    @Test func trackerSmoothsVelocityAndCountsStillness() {
        var tracker = PointerTracker()
        var pointer = tracker.update(to: .zero, dt: 1.0 / 60)
        for i in 1...30 { pointer = tracker.update(to: CGPoint(x: Double(i) * 10, y: 0), dt: 1.0 / 60) }
        #expect(abs(pointer.velocity.x - 600) < 10 && pointer.still == 0)
        for _ in 0..<90 { pointer = tracker.update(to: CGPoint(x: 300, y: 0), dt: 1.0 / 60) }
        #expect(pointer.speed < 5 && pointer.still > 1)
    }

    @Test(arguments: [InteractiveWallpaper.Style.fox, .koi, .jellyfish, .butterflies, .dragon])
    func draggedAndThrownCompanionsStayOnTheDesk(style: InteractiveWallpaper.Style) {
        let world = CompanionWorld(bounds: Self.screen.size)
        let settings = InteractiveWallpaper(style: style)
        var population = Self.population(style)
        Self.run(&population, world, settings, seconds: 1)

        let missed = population.grab(at: CGPoint(x: -50, y: -50), settings: settings)
        #expect(!missed)
        let start = Self.handle(population)
        let caught = population.grab(at: start, settings: settings)
        #expect(caught)
        let hand = CGPoint(x: 700, y: 300)
        population.drag(to: hand)
        Self.run(&population, world, settings, seconds: 1)
        #expect(Self.positions(population).contains { hypot($0.x - hand.x, $0.y - hand.y) < 30 },
                "\(style) did not follow the hand")

        population.release(velocity: CGPoint(x: 9000, y: -4000))
        #expect(!population.isHolding)
        var farthest = 0.0
        for _ in 0..<(120 * 5) {
            population.step(dt: 1.0 / 120, world: world, settings: settings)
            for point in Self.positions(population) {
                #expect(Self.screen.contains(point), "\(style) left the desk at \(point)")
                farthest = max(farthest, hypot(point.x - hand.x, point.y - hand.y))
            }
        }
        #expect(farthest > 150, "\(style) was not thrown")
    }

    @Test func aThrowOnASolidDeskComesDownOnASurface() {
        var world = CompanionSurfaceTests.world([])
        let settings = InteractiveWallpaper(style: .fox)
        var fox = FoxCompanion(bounds: Self.screen.size)
        for _ in 0..<240 { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
        fox.grab(0, at: fox.position)
        fox.drag(to: CGPoint(x: 700, y: 200))
        for _ in 0..<120 { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
        #expect(fox.activity == .airborne && abs(fox.position.y - 200) < 10)
        fox.release(velocity: CGPoint(x: 1200, y: -600))
        world.pointer = nil
        for _ in 0..<480 { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
        #expect(abs(fox.position.y + 24 - CompanionSurfaceTests.floor) < 1)
        #expect(fox.activity != .airborne)
    }

    @Test func koiFleeARushingPointerAndVisitARestingOne() {
        var world = CompanionWorld(bounds: Self.screen.size)
        let settings = InteractiveWallpaper(style: .koi)
        var koi = KoiCompanion(bounds: Self.screen.size)
        let fish = koi.fish[0].position
        world.pointer = CompanionPointer(position: CGPoint(x: fish.x + 40, y: fish.y),
                                         velocity: CGPoint(x: -1500, y: 0))
        koi.step(dt: 1.0 / 120, world: world, settings: settings)
        #expect(koi.fish[0].splashTimer > 0)

        koi = KoiCompanion(bounds: Self.screen.size)
        let spot = CGPoint(x: fish.x + 300, y: fish.y)
        world.pointer = CompanionPointer(position: spot, still: 5)
        var closest = Double.greatestFiniteMagnitude
        for _ in 0..<(120 * 6) {
            koi.step(dt: 1.0 / 120, world: world, settings: settings)
            closest = min(closest, hypot(koi.fish[0].position.x - spot.x, koi.fish[0].position.y - spot.y))
        }
        #expect(closest < 130, "came no closer than \(closest)")
    }

    @Test func aButterflyLandsOnARestingPointerAndLeavesWhenItMoves() {
        var world = CompanionWorld(bounds: Self.screen.size)
        let settings = InteractiveWallpaper(style: .butterflies)
        var swarm = ButterflyCompanion(bounds: Self.screen.size)
        let spot = swarm.butterflies[0].position
        world.pointer = CompanionPointer(position: spot, still: 3)
        var landed = false
        for _ in 0..<(120 * 12) where !landed {
            swarm.step(dt: 1.0 / 120, world: world, settings: settings)
            landed = swarm.butterflies.contains { $0.rest?.isDown == true }
        }
        #expect(landed)
        world.pointer = CompanionPointer(position: CGPoint(x: spot.x + 200, y: spot.y),
                                         velocity: CGPoint(x: 500, y: 0))
        for _ in 0..<60 { swarm.step(dt: 1.0 / 120, world: world, settings: settings) }
        #expect(swarm.butterflies.allSatisfy { $0.rest?.isDown != true })
    }

    @Test func foxPadsTowardsASlowPointerAndHopsFromARushingOne() {
        var world = CompanionWorld(bounds: Self.screen.size)
        let settings = InteractiveWallpaper(style: .fox)
        var fox = FoxCompanion(bounds: Self.screen.size)
        let start = fox.position
        world.pointer = CompanionPointer(position: CGPoint(x: start.x + 300, y: start.y), still: 2)
        for _ in 0..<(120 * 3) { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
        #expect(fox.position.x > start.x + 100)

        fox = FoxCompanion(bounds: Self.screen.size)
        world.pointer = CompanionPointer(position: CGPoint(x: start.x + 50, y: start.y),
                                         velocity: CGPoint(x: -2000, y: 0))
        for _ in 0..<60 { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
        #expect(fox.position.x < start.x - 60)
    }
}

@Suite struct CompanionWaterTests {
    static let screen = CompanionPointerTests.screen

    @Test func aWavefrontShovesOnlyWhatItIsPassing() {
        let ripple = CompanionRipple(center: .zero, age: 0.3, duration: 1, maxRadius: 100, push: 600)
        let front = ripple.radius
        #expect(ripple.shove(at: CGPoint(x: front, y: 0), dt: 0.1).x > 30)
        #expect(ripple.shove(at: CGPoint(x: front + 40, y: 0), dt: 0.1) == .zero)
        #expect(ripple.shove(at: .zero, dt: 0.1) == .zero)
        #expect(CompanionRipple(center: .zero, age: 0.3, duration: 1, maxRadius: 100)
            .shove(at: CGPoint(x: front, y: 0), dt: 0.1) == .zero)
    }

    @Test func koiStayTogetherAndClearOfTheEdges() {
        let settings = InteractiveWallpaper(style: .koi)
        var koi = KoiCompanion(bounds: Self.screen.size)
        var spread = 0.0, samples = 0.0, pinned = 0
        for step in 0..<(120 * 60) {
            koi.step(dt: 1.0 / 120, settings: settings)
            guard step > 120 * 10, step % 60 == 0 else { continue }
            let points = koi.fish.map(\.position)
            for point in points {
                spread += points.map { hypot($0.x - point.x, $0.y - point.y) }.filter { $0 > 0 }.min() ?? 0
                samples += 1
                // 20 points from an edge is the hard stop; a fish should turn before meeting it
                if min(point.x, point.y, Self.screen.width - point.x, Self.screen.height - point.y) < 21 { pinned += 1 }
            }
        }
        #expect(spread / samples < 260, "nearest neighbour averaged \(spread / samples)")
        #expect(Double(pinned) / samples < 0.02, "pinned to the wall \(pinned) of \(Int(samples))")
    }

    /// Anything the pointer, the windows and the clicks can do must leave every creature somewhere real.
    @Test(arguments: [InteractiveWallpaper.Style.fox, .koi, .jellyfish, .butterflies, .dragon])
    func randomHandlingNeverLosesACreature(style: InteractiveWallpaper.Style) {
        var random = SystemRandomNumberGenerator()
        let settings = InteractiveWallpaper(style: style)
        var population = CompanionPointerTests.population(style)
        var world = CompanionSurfaceTests.world([])
        func anywhere() -> CGPoint {
            CGPoint(x: .random(in: -200...1640, using: &random), y: .random(in: -200...1100, using: &random))
        }
        for step in 0..<(120 * 40) {
            if step % 90 == 0 {
                world = CompanionSurfaceTests.world((0..<Int.random(in: 0...4, using: &random)).map { n in
                    CompanionSurfaceTests.window(CGWindowID(n + 1), CGRect(
                        origin: anywhere(), size: CGSize(width: .random(in: 100...900, using: &random),
                                                         height: .random(in: 90...600, using: &random))))
                })
                world.isSolid = Bool.random(using: &random)
                world.pointer = Bool.random(using: &random) ? CompanionPointer(
                    position: anywhere(), velocity: CGPoint(x: .random(in: -4000...4000, using: &random),
                                                            y: .random(in: -4000...4000, using: &random)),
                    still: .random(in: 0...3, using: &random)) : nil
            }
            if step % 200 == 40 { population.handleClick(at: anywhere(), world: world, settings: settings) }
            if step % 310 == 0, let first = CompanionPointerTests.positions(population).randomElement() {
                if population.grab(at: first, settings: settings) { population.drag(to: anywhere()) }
            }
            if step % 310 == 100 {
                population.release(velocity: CGPoint(x: .random(in: -9000...9000, using: &random),
                                                     y: .random(in: -9000...9000, using: &random)))
            }
            population.step(dt: 1.0 / 120, world: world, settings: settings)
            if step % 30 == 0 {
                for point in CompanionPointerTests.positions(population) {
                    #expect(point.x.isFinite && point.y.isFinite, "\(style) at step \(step)")
                    #expect(Self.screen.insetBy(dx: -60, dy: -60).contains(point) || population.isHolding,
                            "\(style) left the desk at \(point), step \(step)")
                }
            }
        }
    }
}
