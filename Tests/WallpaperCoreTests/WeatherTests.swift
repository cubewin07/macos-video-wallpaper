import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

@Suite struct WeatherTests {
    static let window = CGRect(x: 500, y: 400, width: 420, height: 300)

    static func world(_ windows: [CGRect] = [window]) -> CompanionWorld {
        CompanionSurfaceTests.world(windows.enumerated().map { CompanionSurfaceTests.window(UInt32($0 + 1), $1) })
    }

    static func sky(_ kind: DeskWeather.Kind, amount: Double = 1, wind: Double = 0) -> WeatherSky {
        var sky = WeatherSky()
        sky.set(DeskWeather(isOn: true, kind: kind, amount: amount, wind: wind))
        return sky
    }

    static func run(_ sky: inout WeatherSky, _ world: CompanionWorld, seconds: Double, movers: [WeatherMover] = [],
                    isPond: Bool = false) {
        for _ in 0..<Int(seconds * 60) { sky.step(dt: 1.0 / 60, world: world, movers: movers, isPond: isPond) }
    }

    static func snow(_ sky: WeatherSky, on id: UInt32) -> Double {
        sky.drifts.filter { $0.ledge.id == id }.flatMap(\.heights).reduce(0, +)
    }

    @Test func snowPilesUpOnWindowsWithSlopesItCanHold() throws {
        var sky = Self.sky(.snow)
        Self.run(&sky, Self.world(), seconds: 90)
        let drift = try #require(sky.drifts.first { $0.ledge.id == 1 })
        #expect(drift.deepest > 3 && drift.deepest <= 22, "\(drift.deepest)")
        for (a, b) in zip(drift.heights, drift.heights.dropFirst()) { #expect(abs(a - b) < WeatherSky.Drift.cell * 0.9) }
        #expect(Self.snow(sky, on: 0) > 100)
        #expect(sky.drops.count < 320)
    }

    @Test func snowFallsOffAWindowThatIsMoved() {
        var sky = Self.sky(.snow)
        Self.run(&sky, Self.world(), seconds: 60)
        let before = Self.snow(sky, on: 1)
        Self.run(&sky, Self.world([Self.window.offsetBy(dx: 2, dy: 0)]), seconds: 0.05)
        #expect(Self.snow(sky, on: 1) > before * 0.9, "a nudge keeps it")
        let floor = Self.snow(sky, on: 0)
        Self.run(&sky, Self.world([Self.window.offsetBy(dx: 80, dy: 0)]), seconds: 0.05)
        #expect(Self.snow(sky, on: 1) < 2, "\(Self.snow(sky, on: 1))")
        #expect(sky.drops.contains { $0.isLoose })
        Self.run(&sky, Self.world([]), seconds: 5)
        #expect(Self.snow(sky, on: 0) > floor && !sky.drops.contains { $0.isLoose })
    }

    @Test func aBallLeavesATrackAndSnowMeltsAfterwards() throws {
        var sky = Self.sky(.snow)
        let world = Self.world([])
        Self.run(&sky, world, seconds: 90)
        let ball = WeatherMover(position: CGPoint(x: 700, y: 800), velocity: .zero, radius: 30)
        Self.run(&sky, world, seconds: 0.05, movers: [ball])
        let floor = try #require(sky.drifts.first)
        #expect(floor.height(at: 700) < 2 && floor.height(at: 600) > 3)
        sky.set(DeskWeather(isOn: false))
        #expect(!sky.isClear)
        Self.run(&sky, world, seconds: 60)
        #expect(sky.isClear, "\(sky.drops.count) drops, \(sky.drifts.count) drifts")
    }

    @Test func rainLeansWithTheWindAndSplashesOnWindows() {
        var sky = Self.sky(.rain, wind: 1)
        Self.run(&sky, Self.world(), seconds: 4)
        let lean = sky.drops.map { $0.velocity.x / $0.velocity.y }.reduce(0, +) / Double(sky.drops.count)
        #expect(lean > 0.08, "\(lean)")
        #expect(!sky.splashes.isEmpty)
        // None of it falls through a window
        #expect(!sky.drops.contains { Self.window.insetBy(dx: 40, dy: 30).contains($0.position) && $0.velocity.x == 0 })
        var pond = Self.sky(.rain)
        Self.run(&pond, Self.world(), seconds: 4, isPond: true)
        #expect(pond.ripples.count > 5 && pond.splashes.isEmpty)
    }

    @Test func leavesFlutterSettleAndAreBlownUpAgain() {
        var sky = Self.sky(.leaves)
        let world = Self.world([])
        var turned = false, rose = false
        for _ in 0..<(60 * 30) {
            sky.step(dt: 1.0 / 60, world: world)
            turned = turned || sky.drops.contains { $0.velocity.x > 40 } && sky.drops.contains { $0.velocity.x < -40 }
            #expect(sky.drops.allSatisfy { $0.position.x.isFinite && hypot($0.velocity.x, $0.velocity.y) < 900 })
        }
        #expect(turned && sky.leaves.count > 5, "\(sky.leaves.count) lie about")
        let lying = sky.leaves.count
        sky.puff(at: sky.leaves[0].position)
        #expect(sky.leaves.count < lying)
        rose = sky.drops.contains { $0.isLoose && $0.velocity.y < 0 }
        #expect(rose)
    }

    @Test func windPushesABallAlongTheFloor() {
        var world = CompanionSurfaceTests.world([])
        var box = ToyTests.box([.beachBall])
        ToyTests.place(&box, at: CGPoint(x: 300, y: 799), world)
        world.wind = DeskWind(strength: 1)
        for i in 0..<(120 * 5) {
            world.wind.time = Double(i) / 120
            _ = box.step(dt: 1.0 / 120, world: world, medium: .air)
        }
        #expect(box.toys[0].position.x > 360, "\(box.toys[0].position.x)")
    }

    @Test func weatherKeepsToTheMonitorsThatPlay() {
        let next = CompanionSurfaceTests.screen.offsetBy(dx: 1440, dy: 0)
        let world = CompanionWorld(screens: [.init(frame: CompanionSurfaceTests.screen), .init(frame: next, isActive: false)])
        var sky = Self.sky(.snow, wind: 1)
        Self.run(&sky, world, seconds: 20)
        #expect(sky.drops.filter { $0.home == 1 }.allSatisfy { $0.position.y <= 0 })
        #expect(sky.drops.filter { $0.home == 0 }.allSatisfy { $0.position.x > -60 && $0.position.x < 1500 })
        // The second monitor is unplugged
        Self.run(&sky, CompanionWorld(screens: [world.screens[0]]), seconds: 1)
        #expect(sky.drops.allSatisfy { $0.home == 0 })
    }

    @Test func theLastRingsOnAPondFadeOnceTheRainStops() {
        var pond = Self.sky(.rain)
        Self.run(&pond, Self.world(), seconds: 4, isPond: true)
        pond.set(DeskWeather(isOn: false, kind: .rain))
        Self.run(&pond, Self.world(), seconds: 4, isPond: true)
        #expect(pond.drops.isEmpty && pond.ripples.isEmpty, "\(pond.ripples.count) rings left")
        #expect(pond.isClear)
    }

    @Test func snowStaysOnAMonitorWhilePausedAndAfterwards() {
        let next = CompanionSurfaceTests.screen.offsetBy(dx: 1440, dy: 0)
        func world(secondPlays: Bool) -> CompanionWorld {
            var world = CompanionWorld(screens: [.init(frame: CompanionSurfaceTests.screen), .init(frame: next, isActive: secondPlays)])
            world.furnish(with: WindowSnapshot(windows: [CompanionSurfaceTests.window(1, Self.window.offsetBy(dx: 1440, dy: 0))]))
            return world
        }
        func lying(_ sky: WeatherSky) -> Double {
            sky.drifts.filter { $0.ledge.minX >= 1440 }.flatMap(\.heights).reduce(0, +)
        }
        var sky = Self.sky(.snow)
        Self.run(&sky, world(secondPlays: true), seconds: 60)
        let before = lying(sky)
        #expect(before > 100)
        // A full-screen app covers the second monitor for a while
        Self.run(&sky, world(secondPlays: false), seconds: 10)
        #expect(lying(sky) == before, "nothing moves there")
        Self.run(&sky, world(secondPlays: true), seconds: 0.1)
        #expect(lying(sky) > before * 0.95, "\(lying(sky)) of \(before)")
    }

    @Test func settingsReadWhatOtherVersionsWrote() throws {
        let old = try JSONDecoder().decode(DeskWeather.self, from: Data(#"{"isOn":true,"kind":"frogs","wind":-7}"#.utf8))
        #expect(old.isOn && old.kind == .snow && old.wind == -1 && old.amount == 0.5)
        #expect(try JSONDecoder().decode(DeskWeather.self, from: Data("{}".utf8)) == .standard)
    }
}
