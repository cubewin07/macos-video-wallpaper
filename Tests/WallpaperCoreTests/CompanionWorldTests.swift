import CoreGraphics
import Testing
@testable import WallpaperCore

@Suite struct CompanionWorldTests {
    /// A laptop on the left and a taller monitor on the right, sharing y 200...1000.
    static let left = CGRect(x: 0, y: 200, width: 1440, height: 900)
    static let right = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    static let desk = CompanionWorld(screens: [.init(frame: left), .init(frame: right)])

    static func homes() -> [CompanionPopulation.Home] {
        [.init(frame: left, slot: 0, seed: 11), .init(frame: right, slot: 1, seed: 22)]
    }

    @Test func onlySharedEdgesAreOpen() {
        let world = Self.desk
        #expect(world.isOpen(.right, of: Self.left, at: CGPoint(x: 1430, y: 600)))
        #expect(!world.isOpen(.right, of: Self.left, at: CGPoint(x: 1430, y: 1090)))
        #expect(!world.isOpen(.left, of: Self.left, at: CGPoint(x: 10, y: 600)))
        #expect(world.neighbors(of: Self.left).map(\.frame) == [Self.right])
        #expect(world.neighbors(of: Self.left)[0].portal == CGPoint(x: 1440, y: 640))
    }

    @Test func confineLetsCreaturesThroughSharedEdgesOnly() {
        let world = Self.desk
        let pad: (CGRect) -> CompanionWorld.Padding = { _ in .init(40) }
        // Across the seam: untouched
        #expect(world.confine(CGPoint(x: 1450, y: 600), padding: pad) == CGPoint(x: 1450, y: 600))
        #expect(world.confine(CGPoint(x: 1435, y: 600), padding: pad) == CGPoint(x: 1435, y: 600))
        // Below the shared stretch there is no second screen at x 1445
        let corner = world.confine(CGPoint(x: 1445, y: 1095), padding: pad)
        #expect(corner.y <= 1060 && corner.x >= 1400)
        // Far outside the outer edge
        #expect(world.confine(CGPoint(x: -500, y: 600), padding: pad).x == 40)
    }

    @Test func pausedScreenFreezesAndClosesTheSeam() {
        var world = Self.desk
        world.screens[1].isActive = false
        #expect(world.isFrozen(CGPoint(x: 2000, y: 500)))
        #expect(!world.isFrozen(CGPoint(x: 700, y: 500)))
        #expect(world.neighbors(of: Self.left).isEmpty)
        #expect(world.confine(CGPoint(x: 1600, y: 600), padding: { _ in .init(20) }).x == 1420)

        var population = CompanionPopulation(style: .koi, homes: Self.homes())
        let before = population.koi!.fish.filter { Self.right.contains($0.position) }.map(\.position)
        for _ in 0..<600 { population.step(dt: 1.0 / 60, world: world, settings: InteractiveWallpaper()) }
        let after = population.koi!.fish.filter { Self.right.contains($0.position) }.map(\.position)
        #expect(before == after)
    }

    @Test(arguments: [InteractiveWallpaper.Style.koi, .jellyfish, .butterflies, .dragon, .fox])
    func companionsCrossToTheOtherScreen(style: InteractiveWallpaper.Style) {
        var population = CompanionPopulation(style: style, homes: Self.homes())
        func positions() -> [CGPoint] {
            population.foxes.map(\.position) + population.dragons.map(\.position)
                + (population.koi?.creaturePositions ?? []) + (population.jellyfish?.creaturePositions ?? [])
                + (population.butterflies?.creaturePositions ?? [])
        }
        func side(_ point: CGPoint) -> Bool { point.x < Self.right.minX }
        var last = positions()
        var crossed = false
        let settings = InteractiveWallpaper(style: style, strength: 1.2)
        for second in 0..<240 {
            for _ in 0..<60 { population.step(dt: 1.0 / 60, world: Self.desk, settings: settings) }
            let now = positions()
            crossed = crossed || zip(last, now).contains { side($0) != side($1) }
            // Foxes nap; a click far away wakes one and draws it over
            if style == .fox && second % 12 == 0 {
                population.handleClick(at: CGPoint(x: second % 24 == 0 ? 2400 : 500, y: 700),
                                       world: Self.desk, settings: settings)
            }
            for point in now {
                #expect(point.x.isFinite && point.y.isFinite)
                #expect(Self.left.insetBy(dx: -1, dy: -1).contains(point)
                    || Self.right.insetBy(dx: -1, dy: -1).contains(point), "outside the desk: \(point)")
            }
            last = now
        }
        #expect(crossed, "\(style) never changed screens")
    }

    @Test func fixedStepsMatchAcrossFrameRates() {
        var slow = FixedStepClock(), fast = FixedStepClock()
        let atThirty = (0..<30).reduce(0) { total, _ in total + slow.steps(for: 1.0 / 30) }
        let atOneTwenty = (0..<120).reduce(0) { total, _ in total + fast.steps(for: 1.0 / 120) }
        #expect(atThirty == 120 && atOneTwenty == 120)

        // A jittery 60 fps display still advances two steps a frame
        var jittery = FixedStepClock()
        #expect((0..<60).allSatisfy { jittery.steps(for: 1.0 / 60 + ($0 % 2 == 0 ? 0.0004 : -0.0004)) == 2 })
    }
}
