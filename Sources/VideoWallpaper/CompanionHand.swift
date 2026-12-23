import CoreGraphics
import QuartzCore
import WallpaperCore

/// One press on a desk, from button down to button up: a click, or a creature dragged and thrown.
@MainActor
struct CompanionHand {
    let scene: CompanionScene
    private let start: CGPoint
    /// Found when the button went down: a running fox has left the spot before a drag shows itself.
    private let creature: CompanionPopulation.Creature?
    private var isDrag = false
    private var samples: [(point: CGPoint, time: CFTimeInterval)]

    init(pressing point: CGPoint, in scene: CompanionScene, settings: InteractiveWallpaper,
         toysOnly: Bool = false) {
        self.scene = scene
        start = point
        let found = scene.population.creature(at: point, settings: settings)
        creature = toysOnly && found?.isToy == false ? nil : found
        samples = [(point, CACurrentMediaTime())]
    }

    mutating func move(to point: CGPoint) {
        if !isDrag, hypot(point.x - start.x, point.y - start.y) > 4 {
            if let creature {
                scene.population.grab(creature, at: point)
                isDrag = true
            }
        }
        guard isDrag else { return }
        scene.population.drag(to: point)
        let now = CACurrentMediaTime()
        samples.append((point, now))
        samples.removeAll { now - $0.time > 0.1 }
    }

    /// The press ended without a release (playback paused, the switch went off): lets go gently.
    func cancel() {
        if isDrag { scene.population.release(velocity: .zero) }
    }

    /// Throws what is held, or passes the press on as a click.
    func end(at point: CGPoint, settings: InteractiveWallpaper) {
        guard isDrag else {
            scene.population.handleClick(at: point, world: scene.world, settings: settings)
            return
        }
        // The hand's speed over the last moments; a pause before letting go throws nothing
        var velocity = CGPoint.zero
        if let first = samples.first, let last = samples.last,
           last.time - first.time > 0.01, CACurrentMediaTime() - last.time < 0.08 {
            let span = last.time - first.time
            velocity = CGPoint(x: (last.point.x - first.point.x) / span, y: (last.point.y - first.point.y) / span)
        }
        scene.population.release(velocity: velocity)
    }
}
