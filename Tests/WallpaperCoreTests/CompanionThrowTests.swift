import CoreGraphics
import Testing
@testable import WallpaperCore

@Suite struct CompanionThrowTests {
    static let screen = CompanionSurfaceTests.screen
    static let floor = CompanionSurfaceTests.floor
    static let foot = CompanionSurfaceTests.foot

    static func step(_ fox: inout FoxCompanion, _ world: CompanionWorld) {
        fox.step(dt: 1.0 / 120, world: world, settings: CompanionSurfaceTests.settings)
    }

    @Test func aFastBodyHitsTheNearSideOfAWindow() {
        var world = CompanionSurfaceTests.world([
            CompanionSurfaceTests.window(1, CGRect(x: 600, y: 200, width: 200, height: 400)),
        ])
        // One stride clears the whole window, and it is still struck
        let hit = world.collision(from: CGPoint(x: 300, y: 400), to: CGPoint(x: 1100, y: 400), radius: 20)
        #expect(hit?.normal == CGVector(dx: -1, dy: 0))
        #expect(abs((hit?.point.x ?? 0) - 579.5) < 0.01)
        #expect(world.collision(from: CGPoint(x: 700, y: 900), to: CGPoint(x: 700, y: 300), radius: 20)?.normal
            == CGVector(dx: 0, dy: 1))
        #expect(world.collision(from: CGPoint(x: 300, y: 100), to: CGPoint(x: 1100, y: 100), radius: 20) == nil)
        #expect(world.collision(from: CGPoint(x: 700, y: 400), to: CGPoint(x: 900, y: 400), radius: 20) == nil)
        world.isSolid = false
        #expect(world.collision(from: CGPoint(x: 300, y: 400), to: CGPoint(x: 1100, y: 400), radius: 20) == nil)
    }

    @Test(arguments: [InteractiveWallpaper.Style.koi, .jellyfish, .butterflies, .dragon])
    func aThrownCreatureBouncesOffAWindow(style: InteractiveWallpaper.Style) {
        let window = CGRect(x: 800, y: 0, width: 300, height: 830)
        let world = CompanionSurfaceTests.world([CompanionSurfaceTests.window(1, window)])
        let settings = InteractiveWallpaper(style: style)
        var population = CompanionPointerTests.population(style)
        let grabbed = population.grab(at: CompanionPointerTests.handle(population), settings: settings)
        #expect(grabbed)
        let hand = CGPoint(x: 600, y: 420)
        population.drag(to: hand)
        CompanionPointerTests.run(&population, world, settings, seconds: 1.5)
        guard let thrown = CompanionPointerTests.positions(population).indices.min(by: {
            let points = CompanionPointerTests.positions(population)
            return hypot(points[$0].x - hand.x, points[$0].y - hand.y) < hypot(points[$1].x - hand.x, points[$1].y - hand.y)
        }) else { return }
        population.release(velocity: CGPoint(x: 1600, y: 0))
        var farthest = 0.0
        for _ in 0..<80 {
            population.step(dt: 1.0 / 120, world: world, settings: settings)
            farthest = max(farthest, CompanionPointerTests.positions(population)[thrown].x)
        }
        #expect(farthest > 700 && farthest <= window.minX, "\(style) reached \(farthest)")
    }

    @Test func aThrownFoxBouncesTumblesAndLandsOnItsPaws() {
        let world = CompanionSurfaceTests.world([])
        var fox = FoxCompanion(bounds: Self.screen.size)
        for _ in 0..<240 { Self.step(&fox, world) }
        fox.grab(0, at: fox.position)
        fox.drag(to: CGPoint(x: 500, y: 400))
        for _ in 0..<120 { Self.step(&fox, world) }
        fox.release(velocity: CGPoint(x: 700, y: -700))
        var bounces = 0, tilt = 0.0, touchdownTilt = 0.0
        for _ in 0..<600 where fox.activity == .airborne {
            let falling = fox.velocity.y > 0, before = fox.flipAngle
            Self.step(&fox, world)
            tilt = max(tilt, abs(fox.flipAngle))
            if falling && (fox.velocity.y < 0 || fox.activity != .airborne) {
                if fox.velocity.y < 0 { bounces += 1 }
                touchdownTilt = max(touchdownTilt, abs(sin(before / 2)))
            }
        }
        #expect(bounces >= 1 && bounces <= 4)
        #expect(tilt > 1.5, "hardly turned: \(tilt)")
        #expect(touchdownTilt < 0.15, "came down tilted: \(touchdownTilt)")
        #expect(fox.activity != .airborne && abs(fox.position.y + Self.foot - Self.floor) < 1)
    }

    @Test func foxKeepsAMovingWindowsSpeedWhenItCloses() {
        var window = CGRect(x: 300, y: 700, width: 700, height: 120)
        var fox = FoxCompanion(bounds: Self.screen.size)
        for _ in 0..<240 { Self.step(&fox, CompanionSurfaceTests.world([CompanionSurfaceTests.window(7, window)])) }
        #expect(abs(fox.position.y + Self.foot - 700) < 1)
        for step in 0..<60 {
            if step % 12 == 0 { window.origin.x += 40 }
            Self.step(&fox, CompanionSurfaceTests.world([CompanionSurfaceTests.window(7, window)]))
        }
        Self.step(&fox, CompanionSurfaceTests.world([]))
        #expect(fox.activity == .airborne && fox.velocity.x > 150, "left at \(fox.velocity.x)")
    }

    @Test func foxesMakeRoomAndAThrownOneBowlsTheOtherOver() {
        let settings = CompanionSurfaceTests.settings
        let world = CompanionSurfaceTests.world([])
        var foxes = (0..<2).map { FoxCompanion(bounds: Self.screen.size, monitorIndex: $0) }
        for i in 0..<2 {
            foxes[i].translate(by: CGPoint(x: 700 + Double(i) * 6 - foxes[i].position.x, y: 0))
        }
        for _ in 0..<240 {
            for i in 0..<2 { foxes[i].step(dt: 1.0 / 120, world: world, settings: settings) }
            var other = foxes[1]
            FoxCompanion.meet(&foxes[0], &other, dt: 1.0 / 120, scale: 1)
            foxes[1] = other
        }
        #expect(abs(foxes[0].position.x - foxes[1].position.x) > 45)

        let right = foxes[0].position.x > foxes[1].position.x ? 0 : 1
        var thrown = foxes[1 - right], still = foxes[right]
        thrown.enter(.airborne)
        thrown.footing = nil
        thrown.velocity = CGPoint(x: 900, y: 0)
        thrown.isThrown = true
        FoxCompanion.meet(&thrown, &still, dt: 1.0 / 120, scale: 1)
        #expect(still.activity == .airborne && still.velocity.x > 300)
        #expect(thrown.velocity.x < 0)
    }
}
