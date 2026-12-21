import CoreGraphics
import Testing
@testable import WallpaperCore

@Suite struct CompanionSurfaceTests {
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    static let floor: CGFloat = 830
    /// The fox's paws are this far under its position at the default size.
    static let foot: CGFloat = 24
    static let settings = InteractiveWallpaper(style: .fox)

    static func window(_ id: CGWindowID, _ rect: CGRect) -> WindowInfo {
        WindowInfo(id: id, ownerPID: 100, ownerName: "App", layer: 0, bounds: rect, alpha: 1)
    }

    static func world(_ windows: [WindowInfo]) -> CompanionWorld {
        var world = CompanionWorld(screens: [.init(frame: screen, floorY: floor)])
        world.isSolid = true
        (world.ledges, world.obstacles) = WindowSnapshot(windows: windows).companionSurfaces(on: world.screens)
        return world
    }

    static func run(_ fox: inout FoxCompanion, _ world: CompanionWorld, seconds: Double) {
        for _ in 0..<Int(seconds * 120) { fox.step(dt: 1.0 / 120, world: world, settings: settings) }
    }

    @Test func frontWindowsCutLedgesIntoVisiblePieces() {
        let front = Self.window(2, CGRect(x: 500, y: 300, width: 200, height: 400))
        let back = Self.window(1, CGRect(x: 200, y: 400, width: 800, height: 300))
        let ledges = Self.world([front, back]).ledges
        #expect(ledges.filter { $0.id == 1 }.map { [$0.minX, $0.maxX] } == [[200, 500], [700, 1000]])
        #expect(ledges.filter { $0.id == 2 }.map { [$0.minX, $0.maxX] } == [[500, 700]])
        #expect(ledges.contains { $0.id == 0 && $0.y == Self.floor })
    }

    @Test func windowsAtTheMenuBarGiveNoLedge() {
        let maximized = Self.window(1, CGRect(x: 0, y: 25, width: 1440, height: 805))
        let world = Self.world([maximized])
        #expect(world.ledges.map(\.id) == [0])
        #expect(world.obstacles.count == 1)
    }

    @Test func foxDropsToTheFloorAndStandsThere() {
        var fox = FoxCompanion(bounds: Self.screen.size)
        Self.run(&fox, Self.world([]), seconds: 2)
        #expect(abs(fox.position.y + Self.foot - Self.floor) < 1)
        #expect(fox.activity != .airborne)
    }

    @Test func foxLandsOnAWindowRidesItAndFallsWhenItCloses() {
        // The fox starts at 68% of the height, above this window
        let window = CGRect(x: 400, y: 700, width: 640, height: 120)
        var fox = FoxCompanion(bounds: Self.screen.size)
        Self.run(&fox, Self.world([Self.window(7, window)]), seconds: 2)
        #expect(abs(fox.position.y + Self.foot - 700) < 1)

        let x = fox.position.x
        Self.run(&fox, Self.world([Self.window(7, window.offsetBy(dx: 120, dy: -60))]), seconds: 0.5)
        #expect(abs(fox.position.x - (x + 120)) < 2)
        #expect(abs(fox.position.y + Self.foot - 640) < 2)

        Self.run(&fox, Self.world([]), seconds: 1.5)
        #expect(abs(fox.position.y + Self.foot - Self.floor) < 1)
    }

    @Test func foxClimbsToAFireflyAboveAHighLedge() {
        // Two steps up from the floor: the higher one is too far for a single leap
        let windows = [
            Self.window(1, CGRect(x: 150, y: 560, width: 420, height: 270)),
            Self.window(2, CGRect(x: 700, y: 250, width: 500, height: 200)),
        ]
        let world = Self.world(windows)
        var fox = FoxCompanion(bounds: Self.screen.size)
        Self.run(&fox, world, seconds: 2)
        fox.handleClick(at: CGPoint(x: 950, y: 200), world: world, settings: Self.settings)
        var highest = fox.position.y
        var seconds = 0.0
        while !fox.lures.isEmpty && seconds < 12 {
            Self.run(&fox, world, seconds: 0.1)
            highest = min(highest, fox.position.y)
            seconds += 0.1
        }
        #expect(fox.lures.isEmpty, "never reached the firefly")
        #expect(highest < 260, "never climbed: highest \(highest)")
    }

    @Test func foxComesOutFromBehindAWindow() {
        // A window down to the floor, too tall to leap onto, over the fox's starting spot
        let cover = CGRect(x: 500, y: 100, width: 440, height: 730)
        var fox = FoxCompanion(bounds: Self.screen.size)
        Self.run(&fox, Self.world([Self.window(4, cover)]), seconds: 14)
        #expect(!cover.contains(CGPoint(x: fox.position.x, y: fox.position.y - 8)), "still hidden at \(fox.position)")
    }

    @Test func pushPointsOutOfAWindowTowardsTheScreen() {
        let world = Self.world([Self.window(1, CGRect(x: 0, y: 200, width: 600, height: 500))])
        let push = world.obstaclePush(at: CGPoint(x: 100, y: 450), margin: 40)
        // The window reaches the left edge, so the way out is not to the left
        #expect(push != nil && push!.direction.dx >= 0)
        #expect(world.obstaclePush(at: CGPoint(x: 1200, y: 450), margin: 40) == nil)
    }

    @Test(arguments: [InteractiveWallpaper.Style.koi, .jellyfish, .dragon])
    func swimmersMostlyKeepOutOfAWindow(style: InteractiveWallpaper.Style) {
        let window = CGRect(x: 420, y: 220, width: 600, height: 460)
        let world = Self.world([Self.window(1, window)])
        var population = CompanionPopulation(style: style, homes: [.init(frame: Self.screen, slot: 0, seed: 5)])
        let settings = InteractiveWallpaper(style: style)
        var inside = 0, total = 0
        for frame in 0..<(120 * 60) {
            population.step(dt: 1.0 / 60, world: world, settings: settings)
            guard frame > 600 else { continue }
            let positions = (population.koi?.creaturePositions ?? []) + (population.jellyfish?.creaturePositions ?? [])
                + population.dragons.map(\.position)
            total += positions.count
            inside += positions.filter { window.insetBy(dx: 40, dy: 40).contains($0) }.count
        }
        #expect(Double(inside) / Double(total) < 0.05, "\(style) spent \(inside)/\(total) inside the window")
    }

    @Test func butterfliesSettleOnAWindowTopAndLeaveWhenItCloses() {
        let world = Self.world([Self.window(3, CGRect(x: 300, y: 450, width: 800, height: 300))])
        var swarm = ButterflyCompanion(bounds: Self.screen.size)
        let settings = InteractiveWallpaper(style: .butterflies)
        var sat = false
        for _ in 0..<(60 * 60) where !sat {
            swarm.step(dt: 1.0 / 60, world: world, settings: settings)
            sat = swarm.butterflies.contains { $0.rest?.isDown == true && abs($0.position.y - 441) < 4 }
        }
        #expect(sat, "no butterfly ever sat on the window")
        for _ in 0..<30 { swarm.step(dt: 1.0 / 60, world: Self.world([]), settings: settings) }
        #expect(swarm.butterflies.allSatisfy { $0.rest?.isDown != true })
    }
}
