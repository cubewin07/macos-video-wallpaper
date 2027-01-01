import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

@Suite struct ToyTests {
    static let screen = CompanionSurfaceTests.screen
    static let floor = CompanionSurfaceTests.floor

    static func box(_ kinds: [DeskToy.Kind], gravity: Double = 1) -> ToyBox {
        var box = ToyBox()
        box.stock(DeskToys(isOn: true, kinds: kinds, gravity: gravity), in: [screen])
        return box
    }

    /// Puts toy 0 at `point` with a velocity, by hand.
    static func place(_ box: inout ToyBox, at point: CGPoint, velocity: CGPoint = .zero, _ world: CompanionWorld) {
        box.grab(0, at: point)
        for _ in 0..<240 { _ = box.step(dt: 1.0 / 120, world: world, medium: .air) }
        box.release(velocity: velocity)
    }

    static func run(_ box: inout ToyBox, _ world: CompanionWorld, seconds: Double, medium: ToyBox.Medium = .air,
                    each: (ToyBox) -> Void = { _ in }) {
        for _ in 0..<Int(seconds * 120) {
            _ = box.step(dt: 1.0 / 120, world: world, medium: medium)
            each(box)
        }
    }

    @Test func aBallBouncesLowerEachTimeAndComesToRest() {
        let world = CompanionSurfaceTests.world([])
        var box = Self.box([.beachBall])
        Self.place(&box, at: CGPoint(x: 600, y: 300), world)
        var peaks: [Double] = [], falling = true, last = box.toys[0].velocity.y
        Self.run(&box, world, seconds: 12) { box in
            let v = box.toys[0].velocity.y
            if last < 0, v >= 0 { peaks.append(Self.floor - box.toys[0].position.y) }
            falling = v > 0
            last = v
        }
        #expect(peaks.count >= 3 && zip(peaks, peaks.dropFirst()).allSatisfy { $0 >= $1 - 1 }, "\(peaks)")
        #expect(peaks[0] < 530 && peaks[0] > 120)
        #expect(abs(box.toys[0].position.y - (Self.floor - 30)) < 1 && box.toys[0].speed < 20, "\(falling)")
    }

    @Test func aSlidingBallStartsToRollWithoutSlipping() {
        let world = CompanionSurfaceTests.world([])
        var box = Self.box([.beachBall])
        Self.place(&box, at: CGPoint(x: 300, y: Self.floor - 31), velocity: CGPoint(x: 500, y: 0), world)
        Self.run(&box, world, seconds: 0.8)
        let ball = box.toys[0]
        #expect(ball.velocity.x > 100)
        #expect(abs(ball.spin * ball.radius - ball.velocity.x) < 12, "\(ball.spin * ball.radius) vs \(ball.velocity.x)")
    }

    @Test func backspinCarriesABallFurtherUp() {
        let world = CompanionSurfaceTests.world([])
        func peak(spin: Double) -> Double {
            var toy = DeskToy(kind: .beachBall, position: CGPoint(x: 200, y: 600), scale: 1)
            toy.velocity = CGPoint(x: 900, y: -500)
            toy.spin = spin
            var box = ToyBox(toys: [toy])
            var top = Double.infinity
            Self.run(&box, world, seconds: 1) { top = min(top, $0.toys[0].position.y) }
            return top
        }
        #expect(peak(spin: -30) < peak(spin: 0) - 15)
        #expect(peak(spin: 30) > peak(spin: 0) + 10)
    }

    @Test func aBallRestsOnAWindowAndRidesItWhenItMoves() {
        func world(_ x: Double) -> CompanionWorld {
            CompanionSurfaceTests.world([CompanionSurfaceTests.window(1, CGRect(x: x, y: 500, width: 500, height: 250))])
        }
        var box = Self.box([.yarn])
        Self.place(&box, at: CGPoint(x: 600, y: 440), world(400))
        Self.run(&box, world(400), seconds: 2)
        let rest = box.toys[0].position
        #expect(abs(rest.y - 480) < 1)
        for step in 1...30 { Self.run(&box, world(400 + Double(step) * 8), seconds: 0.1) }
        #expect(abs(box.toys[0].position.y - 480) < 1.5)
        #expect(box.toys[0].position.x > rest.x + 60, "dragged along by friction: \(box.toys[0].position.x - rest.x)")
    }

    @Test func aWindowSweptIntoABallBatsItAway() {
        func world(_ x: Double) -> CompanionWorld {
            CompanionSurfaceTests.world([CompanionSurfaceTests.window(1, CGRect(x: x, y: 500, width: 300, height: 330))])
        }
        var box = Self.box([.beachBall])
        Self.place(&box, at: CGPoint(x: 700, y: Self.floor - 31), world(200))
        Self.run(&box, world(200), seconds: 1)
        var fastest = 0.0
        for step in 1...10 { Self.run(&box, world(200 + Double(step) * 40), seconds: 0.1) { fastest = max(fastest, $0.toys[0].velocity.x) } }
        #expect(fastest > 250, "\(fastest)")
        #expect(box.toys[0].position.x - 30 >= 890)
    }

    @Test(arguments: DeskToy.Kind.allCases)
    func toysStayOnTheDeskWhateverHappens(kind: DeskToy.Kind) {
        let windows = [CGRect(x: 100, y: 25, width: 700, height: 805), CGRect(x: 760, y: 400, width: 500, height: 300)]
        let world = CompanionSurfaceTests.world(windows.enumerated().map { CompanionSurfaceTests.window(UInt32($0 + 1), $1) })
        var box = Self.box([kind])
        var rng = CompanionRNG(seed: 11, monitorIndex: 0)
        for _ in 0..<25 {
            box.grab(0, at: CGPoint(x: rng.nextDouble(in: 0...1440), y: rng.nextDouble(in: 0...900)))
            Self.run(&box, world, seconds: 0.4)
            box.release(velocity: CGPoint(x: rng.nextDouble(in: -3000...3000), y: rng.nextDouble(in: -3000...3000)))
            Self.run(&box, world, seconds: 1.2) { box in
                let p = box.toys[0].position
                #expect(p.x.isFinite && p.x > -60 && p.x < 1500 && p.y > -60 && p.y < 900, "\(kind) at \(p)")
            }
            let p = box.toys[0].position, r = box.toys[0].radius
            #expect(p.x >= r - 6 && p.x <= 1440 - r + 6 && p.y <= Self.floor - r + 6, "\(kind) settled at \(p)")
        }
    }

    @Test func aBallCoveredByAWindowComesBackIntoSight() {
        var box = Self.box([.beachBall])
        let open = CompanionSurfaceTests.world([])
        Self.place(&box, at: CGPoint(x: 400, y: 700), open)
        Self.run(&box, open, seconds: 2)
        let cover = CGRect(x: 100, y: 200, width: 700, height: 630)
        let covered = CompanionSurfaceTests.world([CompanionSurfaceTests.window(1, cover)])
        Self.run(&box, covered, seconds: 1)
        #expect(cover.contains(box.toys[0].position) && box.sights.isEmpty, "waits behind it")
        Self.run(&box, covered, seconds: 9)
        #expect(!cover.contains(box.toys[0].position) && box.sights.count == 1)
    }

    @Test func aBallRollsToTheNextMonitorUnlessItsFloorIsHigher() {
        func reach(_ nextFloor: CGFloat) -> Double {
            let next = Self.screen.offsetBy(dx: 1440, dy: 0)
            let world = CompanionWorld(screens: [.init(frame: Self.screen, floorY: 830), .init(frame: next, floorY: nextFloor)])
            var box = Self.box([.beachBall])
            Self.place(&box, at: CGPoint(x: 1200, y: 799), velocity: CGPoint(x: 900, y: 0), world)
            var farthest = 0.0
            Self.run(&box, world, seconds: 3) { farthest = max(farthest, $0.toys[0].position.x) }
            return farthest
        }
        #expect(reach(830) > 1600)
        #expect(reach(700) < 1440)
    }

    @Test func poppedBalloonShovesItsNeighbourAndReturns() {
        let world = CompanionSurfaceTests.world([])
        var box = ToyBox(toys: [DeskToy(kind: .balloon, position: CGPoint(x: 500, y: 700), scale: 1),
                                DeskToy(kind: .beachBall, position: CGPoint(x: 580, y: 700), scale: 1)])
        box.handleClick(on: 0, at: CGPoint(x: 500, y: 700), medium: .air)
        #expect(!box.toys[0].isOut && box.toys[1].velocity.x > 200)
        #expect(box.grabbable(at: CGPoint(x: 500, y: 700)) == nil)
        Self.run(&box, world, seconds: 5)
        #expect(box.toys[0].isOut && box.toys[0].inflation == 1)
    }

    @Test func whatAPoppedBalloonLeavesFadesAlsoOnceTheToysArePutAway() {
        let world = CompanionSurfaceTests.world([])
        var people = CompanionPopulation(style: .koi, homes: [.init(frame: CompanionSurfaceTests.screen, slot: 0, seed: 1)])
        people.stock(DeskToys(isOn: true, kinds: [.balloon]), in: world)
        people.handleClick(at: people.toyBox.toys[0].position, world: world, settings: .standard)
        #expect(!people.toyBox.particles.isEmpty && !people.toyBox.ripples.isEmpty)
        people.stock(DeskToys(isOn: false), in: world)
        for _ in 0..<(120 * 2) { people.step(dt: 1.0 / 120, world: world, settings: .standard) }
        #expect(people.toyBox.particles.isEmpty && people.toyBox.ripples.isEmpty)
    }

    @Test func aBalloonFloatsAndTrailsAnUnstretchedString() {
        let world = CompanionSurfaceTests.world([])
        var box = Self.box([.balloon])
        Self.run(&box, world, seconds: 20) { box in
            guard let cord = box.toys[0].cord else { return }
            for (a, b) in zip(cord.points, cord.points.dropFirst()) {
                #expect(hypot(a.x - b.x, a.y - b.y) < cord.segment * 1.6)
            }
        }
        #expect(box.toys[0].position.y > 100 && box.toys[0].position.y < 450)
    }

    @Test func twoBallsTradeMomentum() {
        var heavy = DeskToy(kind: .yarn, position: CGPoint(x: 300, y: 400), scale: 1)
        heavy.velocity = CGPoint(x: 600, y: 0)
        let light = DeskToy(kind: .beachBall, position: CGPoint(x: 347, y: 400), scale: 1)
        var box = ToyBox(toys: [heavy, light])
        _ = box.step(dt: 1.0 / 120, world: CompanionWorld(bounds: Self.screen.size), medium: .flat(drag: 0))
        let before = 1.8 * 600.0
        let after = 1.8 * box.toys[0].velocity.x + box.toys[1].velocity.x
        #expect(abs(after - before) < 30, "\(after) of \(before)")
        #expect(box.toys[1].velocity.x > box.toys[0].velocity.x)
    }

    @Test(arguments: [InteractiveWallpaper.Style.fox, .koi, .jellyfish, .butterflies, .dragon])
    func creaturesFeelAToyThrownAtThem(style: InteractiveWallpaper.Style) {
        let world = CompanionSurfaceTests.world([])
        let settings = InteractiveWallpaper(style: style)
        func after(_ hits: Bool) -> [CGPoint] {
            var population = CompanionPointerTests.population(style)
            population.stock(DeskToys(isOn: true, kinds: [.yarn]), in: world)
            CompanionPointerTests.run(&population, world, settings, seconds: 0.5)
            if hits {
                let caught = population.grab(at: population.toyBox.toys[0].position, settings: settings)
                #expect(caught)
            }
            for _ in 0..<72 {
                // Swung right at it, wherever it flies
                if hits { population.drag(to: CompanionPointerTests.positions(population)[0]) }
                population.step(dt: 1.0 / 120, world: world, settings: settings)
            }
            return CompanionPointerTests.positions(population)
        }
        let moved = zip(after(true), after(false)).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
        #expect(moved > 4, "\(style) moved \(moved)")
    }

    @Test func aRestedFoxBatsTheBallAbout() {
        let world = CompanionSurfaceTests.world([])
        let settings = InteractiveWallpaper(style: .fox)
        var population = CompanionPointerTests.population(.fox)
        population.stock(DeskToys(isOn: true, kinds: [.beachBall]), in: world)
        var bats = 0, lastPlay = false, wasRising = false, slept = false
        for _ in 0..<(120 * 90) {
            population.step(dt: 1.0 / 120, world: world, settings: settings)
            let ball = population.toyBox.toys[0], fox = population.foxes[0]
            let rising = ball.velocity.y < -400
            if rising && !wasRising && (fox.activity == .playing || fox.activity == .airborne) { bats += 1 }
            wasRising = rising
            lastPlay = lastPlay || fox.activity == .playing
            slept = slept || fox.activity == .sleeping
        }
        #expect(lastPlay && bats >= 3, "\(bats) bats")
    }

    @Test func settingsKeepUnknownToysOutAndSwitchOffWithTheLast() throws {
        let json = #"{"isOn":true,"kinds":["yarn","rocket"],"gravity":9}"#
        var toys = try JSONDecoder().decode(DeskToys.self, from: Data(json.utf8))
        #expect(toys.kinds == [.yarn] && toys.gravity == 1.5 && toys.scale == 1)
        toys.set(.beachBall, out: true)
        #expect(toys.kinds == [.beachBall, .yarn])
        toys.isOn = false
        toys.set(.balloon, out: true)
        #expect(!toys.isOn, "choosing among toys that are put away leaves them there")
        toys.set(.balloon, out: false)
        toys.set(.beachBall, out: false)
        toys.set(.yarn, out: false)
        #expect(!toys.isOn)
        toys.set(.balloon, out: true)
        #expect(toys.isOn && toys.kinds == [.balloon])
    }

    /// A ball in the gap between a window and the wall used to keep the fox there for good.
    @Test func theFoxTiresOfAToyAndMovesOn() {
        let world = WeatherTests.world([CGRect(x: 150, y: 560, width: 420, height: 270),
                                        CGRect(x: 700, y: 330, width: 520, height: 300)])
        var population = CompanionPointerTests.population(.fox)
        population.stock(DeskToys(isOn: true), in: world)
        let settings = InteractiveWallpaper(style: .fox)
        var playing = 0, inGap = 0, samples = 0, asleep = 0, longestSleep = 0
        for step in 0..<(120 * 180) {
            population.step(dt: 1.0 / 120, world: world, settings: settings)
            guard step % 60 == 0 else { continue }
            samples += 1
            let fox = population.foxes[0]
            if fox.activity == .playing { playing += 1 }
            if fox.position.x < 150 { inGap += 1 }
            asleep = fox.activity == .sleeping ? asleep + 1 : 0
            longestSleep = max(longestSleep, asleep)
        }
        #expect(playing > 0)
        #expect(playing < samples / 2)
        #expect(inGap < samples * 3 / 4)
        #expect(longestSleep < 80)
    }

    @Test func windDoesNotHoldTheBalloonAgainstAWall() {
        var world = WeatherTests.world([])
        world.wind = DeskWind(strength: 0.3)
        var box = CompanionPointerTests.population(.fox)
        box.stock(DeskToys(isOn: true, kinds: [.balloon]), in: world)
        let settings = InteractiveWallpaper(style: .fox)
        var pinned = 0
        for step in 0..<(120 * 120) {
            world.wind.time = Double(step) / 120
            box.step(dt: 1.0 / 120, world: world, settings: settings)
            let toy = box.toyBox.toys[0]
            if world.region(of: toy.position).maxX - toy.position.x < toy.radius + 4 { pinned += 1 }
        }
        #expect(pinned < 120 * 20)
    }
}
