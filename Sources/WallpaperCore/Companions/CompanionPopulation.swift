import CoreGraphics
import Foundation

/// Everyone living on one `CompanionWorld`: each screen brings its own creatures, so coats and
/// species stay varied, and schools from several screens swim as one.
public struct CompanionPopulation: Equatable, Sendable {
    /// Where a screen's creatures are born, and what makes them differ from other screens'.
    public struct Home: Equatable, Sendable {
        public var frame: CGRect
        public var slot: Int
        public var seed: UInt64

        public init(frame: CGRect, slot: Int, seed: UInt64) {
            self.frame = frame
            self.slot = slot
            self.seed = seed
        }
    }

    public private(set) var foxes: [FoxCompanion] = []
    public private(set) var koi: KoiCompanion?
    public private(set) var jellyfish: JellyfishCompanion?
    public private(set) var butterflies: ButterflyCompanion?
    public private(set) var dragons: [DragonCompanion] = []
    public private(set) var toyBox = ToyBox()

    /// A nil style leaves the desk to its toys.
    public init(style: InteractiveWallpaper.Style?, homes: [Home], variant: Int? = nil) {
        guard let style else { return }
        func born<T: DesktopCompanion>(_ make: (Home) -> T, at home: Home) -> T {
            var companion = make(home)
            companion.translate(by: home.frame.origin)
            return companion
        }
        for home in homes {
            let size = home.frame.size
            switch style {
            case .koi:
                let school = born({ KoiCompanion(bounds: size, monitorIndex: $0.slot, seed: $0.seed, variant: variant) },
                                  at: home)
                if koi == nil { koi = school } else { koi?.absorb(school) }
            case .jellyfish:
                let bloom = born({ JellyfishCompanion(bounds: size, monitorIndex: $0.slot, seed: $0.seed, variant: variant) },
                                 at: home)
                if jellyfish == nil { jellyfish = bloom } else { jellyfish?.absorb(bloom) }
            case .butterflies:
                let swarm = born({ ButterflyCompanion(bounds: size, monitorIndex: $0.slot, seed: $0.seed, variant: variant) },
                                 at: home)
                if butterflies == nil { butterflies = swarm } else { butterflies?.absorb(swarm) }
            case .dragon:
                dragons.append(born({ DragonCompanion(bounds: size, monitorIndex: $0.slot, seed: $0.seed, variant: variant) },
                                    at: home))
            case .fox, .ripple, .bloom, .sparks:
                foxes.append(born({ FoxCompanion(bounds: size, monitorIndex: $0.slot, seed: $0.seed, variant: variant) },
                                  at: home))
            }
        }
    }

    fileprivate enum Kind: Equatable, Sendable {
        case fox, koi, jellyfish, butterflies, dragon, toy
    }

    /// Takes toys out or puts them away; the creatures stay as they are.
    public mutating func stock(_ toys: DeskToys, in world: CompanionWorld) {
        let held = holding?.kind == .toy
        toyBox.stock(toys, in: world.screens.filter(\.isActive).map(\.frame))
        if held && toyBox.hold == nil { holding = nil }
    }

    /// Takes over the toys of the population that lived here before.
    public mutating func adopt(_ box: ToyBox) {
        toyBox = box
        toyBox.hold = nil
    }

    /// Water or an open floor seen from above, or air over a floor seen from the side.
    func medium(in world: CompanionWorld) -> ToyBox.Medium {
        if koi != nil { return .flat(drag: 0.8) }
        if jellyfish != nil { return .flat(drag: 1.1) }
        return foxes.isEmpty || world.isSolid ? .air : .flat(drag: 1.6)
    }

    /// One creature, wherever it has moved to since it was found.
    public struct Creature: Equatable, Sendable {
        fileprivate var kind: Kind
        fileprivate var companion: Int
        fileprivate var number: Int

        public var isToy: Bool { kind == .toy }
    }

    /// Which companion is in the hand.
    private var holding: (kind: Kind, companion: Int)?

    public var isHolding: Bool { holding != nil }

    /// The creature that would be picked up at `point`.
    public func creature(at point: CGPoint, settings: InteractiveWallpaper) -> Creature? {
        let scale = CompanionMath.scaleFactor(for: settings.size)
        if let i = toyBox.grabbable(at: point) { return Creature(kind: .toy, companion: 0, number: i) }
        for (n, fox) in foxes.enumerated() {
            if let i = fox.grabbable(at: point, scale: scale) { return Creature(kind: .fox, companion: n, number: i) }
        }
        for (n, dragon) in dragons.enumerated() {
            if let i = dragon.grabbable(at: point, scale: scale) { return Creature(kind: .dragon, companion: n, number: i) }
        }
        if let i = koi?.grabbable(at: point, scale: scale) { return Creature(kind: .koi, companion: 0, number: i) }
        if let i = jellyfish?.grabbable(at: point, scale: scale) { return Creature(kind: .jellyfish, companion: 0, number: i) }
        if let i = butterflies?.grabbable(at: point, scale: scale) { return Creature(kind: .butterflies, companion: 0, number: i) }
        return nil
    }

    /// Any one creature, for previews.
    public var firstCreature: Creature? {
        let kinds: [(Kind, Bool)] = [(.fox, !foxes.isEmpty), (.dragon, !dragons.isEmpty), (.koi, koi != nil),
                                     (.jellyfish, jellyfish != nil), (.butterflies, butterflies != nil)]
        return kinds.first { $0.1 }.map { Creature(kind: $0.0, companion: 0, number: 0) }
    }

    public func canGrab(at point: CGPoint, settings: InteractiveWallpaper) -> Bool {
        creature(at: point, settings: settings) != nil
    }

    /// Picks up the creature under `point`. False when there is none.
    @discardableResult
    public mutating func grab(at point: CGPoint, settings: InteractiveWallpaper) -> Bool {
        guard let found = creature(at: point, settings: settings) else { return false }
        grab(found, at: point)
        return true
    }

    /// Picks up a creature found earlier, even if it has moved on; it is drawn to `point`.
    public mutating func grab(_ found: Creature, at point: CGPoint) {
        holding = (found.kind, found.companion)
        switch found.kind {
        case .fox: foxes[found.companion].grab(found.number, at: point)
        case .dragon: dragons[found.companion].grab(found.number, at: point)
        case .koi: koi?.grab(found.number, at: point)
        case .jellyfish: jellyfish?.grab(found.number, at: point)
        case .butterflies: butterflies?.grab(found.number, at: point)
        case .toy: toyBox.grab(found.number, at: point)
        }
    }

    public mutating func drag(to point: CGPoint) {
        guard let holding else { return }
        switch holding.kind {
        case .fox: foxes[holding.companion].drag(to: point)
        case .dragon: dragons[holding.companion].drag(to: point)
        case .koi: koi?.drag(to: point)
        case .jellyfish: jellyfish?.drag(to: point)
        case .butterflies: butterflies?.drag(to: point)
        case .toy: toyBox.hold?.target = point
        }
    }

    public mutating func release(velocity: CGPoint) {
        guard let holding else { return }
        switch holding.kind {
        case .fox: foxes[holding.companion].release(velocity: velocity)
        case .dragon: dragons[holding.companion].release(velocity: velocity)
        case .koi: koi?.release(velocity: velocity)
        case .jellyfish: jellyfish?.release(velocity: velocity)
        case .butterflies: butterflies?.release(velocity: velocity)
        case .toy: toyBox.release(velocity: velocity)
        }
        self.holding = nil
    }

    public static func == (a: CompanionPopulation, b: CompanionPopulation) -> Bool {
        a.foxes == b.foxes && a.koi == b.koi && a.jellyfish == b.jellyfish
            && a.butterflies == b.butterflies && a.dragons == b.dragons && a.toyBox == b.toyBox
    }

    public mutating func step(dt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        var world = world
        world.toys = toyBox.sights
        for i in foxes.indices { foxes[i].step(dt: dt, world: world, settings: settings) }
        let scale = CompanionMath.scaleFactor(for: settings.size)
        for i in foxes.indices {
            for j in foxes.indices where j > i {
                var other = foxes[j]
                FoxCompanion.meet(&foxes[i], &other, dt: dt, scale: scale)
                foxes[j] = other
            }
        }
        for i in dragons.indices { dragons[i].step(dt: dt, world: world, settings: settings) }
        koi?.step(dt: dt, world: world, settings: settings)
        jellyfish?.step(dt: dt, world: world, settings: settings)
        butterflies?.step(dt: dt, world: world, settings: settings)
        if !toyBox.isEmpty { stepToys(dt: dt, world: world, scale: scale) }
    }

    /// What wades through the weather.
    public func movers(settings: InteractiveWallpaper) -> [WeatherMover] {
        let scale = CompanionMath.scaleFactor(for: settings.size)
        // A fox treads with its paws, well below its middle
        let paws = foxes.filter { $0.activity != .airborne || $0.velocity.y > 0 }.map {
            WeatherMover(position: CGPoint(x: $0.position.x, y: $0.position.y - $0.jumpHeight + 11 * scale),
                         velocity: $0.velocity, radius: 13 * scale)
        }
        return paws + toyBox.toys.filter(\.isOut).map {
            WeatherMover(position: $0.position, velocity: $0.velocity, radius: $0.radius)
        }
    }

    /// Rain rings on it wherever it falls.
    public var isPond: Bool { koi != nil }

    /// Toys move after the creatures, and what they run into feels it.
    private mutating func stepToys(dt: Double, world: CompanionWorld, scale: Double) {
        var bodies: [CompanionBody] = []
        var owners: [(kind: Kind, companion: Int)] = []
        func add(_ companion: some DesktopCompanion, _ kind: Kind, _ number: Int) {
            let own = companion.bodies(scale: scale)
            bodies += own
            owners += own.map { _ in (kind, number) }
        }
        for (n, fox) in foxes.enumerated() { add(fox, .fox, n) }
        for (n, dragon) in dragons.enumerated() { add(dragon, .dragon, n) }
        if let koi { add(koi, .koi, 0) }
        if let jellyfish { add(jellyfish, .jellyfish, 0) }
        if let butterflies { add(butterflies, .butterflies, 0) }
        let ripples = (koi?.ripples ?? []) + (jellyfish?.ripples ?? [])
        for knock in toyBox.step(dt: dt, world: world, medium: medium(in: world), bodies: bodies,
                                 shove: ripples.filter { $0.push > 0 }) {
            let number = bodies[knock.body].number
            switch owners[knock.body].kind {
            case .fox: foxes[owners[knock.body].companion].bump(number, by: knock.change, scale: scale)
            case .dragon: dragons[owners[knock.body].companion].bump(number, by: knock.change, scale: scale)
            case .koi: koi?.bump(number, by: knock.change, scale: scale)
            case .jellyfish: jellyfish?.bump(number, by: knock.change, scale: scale)
            case .butterflies: butterflies?.bump(number, by: knock.change, scale: scale)
            case .toy: break
            }
        }
    }

    /// A toy under the pointer takes the click. Otherwise a school gets it as a whole; of several
    /// foxes or dragons, the nearest one does.
    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
        if let toy = toyBox.grabbable(at: point) {
            toyBox.handleClick(on: toy, at: point, medium: medium(in: world))
            return
        }
        if let i = foxes.indices.min(by: { foxes[$0].distance(to: point) < foxes[$1].distance(to: point) }) {
            foxes[i].handleClick(at: point, world: world, settings: settings)
        }
        if let i = dragons.indices.min(by: { dragons[$0].distance(to: point) < dragons[$1].distance(to: point) }) {
            dragons[i].handleClick(at: point, world: world, settings: settings)
        }
        koi?.handleClick(at: point, world: world, settings: settings)
        jellyfish?.handleClick(at: point, world: world, settings: settings)
        butterflies?.handleClick(at: point, world: world, settings: settings)
    }
}
