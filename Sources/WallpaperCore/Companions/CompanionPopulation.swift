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

    public init(style: InteractiveWallpaper.Style, homes: [Home], variant: Int? = nil) {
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

    public mutating func step(dt: Double, world: CompanionWorld, settings: InteractiveWallpaper) {
        for i in foxes.indices { foxes[i].step(dt: dt, world: world, settings: settings) }
        for i in dragons.indices { dragons[i].step(dt: dt, world: world, settings: settings) }
        koi?.step(dt: dt, world: world, settings: settings)
        jellyfish?.step(dt: dt, world: world, settings: settings)
        butterflies?.step(dt: dt, world: world, settings: settings)
    }

    /// A school gets the click as a whole; of several foxes or dragons, the nearest one does.
    public mutating func handleClick(at point: CGPoint, world: CompanionWorld, settings: InteractiveWallpaper) {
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
