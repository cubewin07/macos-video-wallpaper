import AppKit
import SwiftUI
import WallpaperCore

/// A companion living in a small world of its own, drawn by the desktop's own code and shrunk to fit.
struct CompanionPreview: NSViewRepresentable {
    /// Nil for a desk with only toys on it.
    let style: InteractiveWallpaper.Style?
    var variant: Int?
    var toys = DeskToys.standard
    var weather = DeskWeather.standard
    /// The little world's size, if not the usual one.
    var room: CGSize?
    var energy = InteractiveWallpaper.standard.strength
    var size = InteractiveWallpaper.standard.size
    var animates = false
    /// Takes clicks, drags and throws, like the desktop does.
    var plays = false
    /// Shows one creature close up instead of the whole scene.
    var isPortrait = false

    func makeNSView(context: Context) -> PreviewView { PreviewView() }

    func updateNSView(_ view: PreviewView, context: Context) {
        view.plays = plays
        view.isPortrait = isPortrait
        view.room = room
        var settings = InteractiveWallpaper(isOn: true, style: style ?? .ripple, strength: energy, size: size,
                                            variant: variant)
        settings.followsCursor = plays
        view.show(settings, toys: toys, weather: weather, animates: animates && !context.environment.accessibilityReduceMotion)
    }

    static func dismantleNSView(_ view: PreviewView, coordinator: ()) { view.stop() }

    final class PreviewView: NSView {
        private var canvas: CompanionCanvasView?
        private var link: CADisplayLink?
        private var lastTick: CFTimeInterval?
        private var clock = FixedStepClock()
        private var animates = false
        var plays = false
        var isPortrait = false
        var room: CGSize?
        private var hand: CompanionHand?
        private var pointer = PointerTracker()
        private var pointerSpot: CGPoint?

        override var isFlipped: Bool { true }
        /// Unless it can be played with, the card behind takes the click.
        override func hitTest(_ point: NSPoint) -> NSView? {
            plays && animates && super.hitTest(point) != nil ? self : nil
        }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            guard plays else { return }
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow,
                                                                  .inVisibleRect], owner: self))
        }

        /// The bounds are scaled to the scene, so a point in them is a point in its world.
        private func spot(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

        override func mouseMoved(with event: NSEvent) {
            guard plays, animates else { return }
            let point = spot(event)
            pointerSpot = point
            guard let canvas else { return }
            let canGrab = canvas.scene.population.canGrab(at: point, settings: canvas.settings)
            (canGrab ? NSCursor.openHand : .arrow).set()
        }

        override func mouseExited(with event: NSEvent) {
            pointerSpot = nil
            if hand == nil { NSCursor.arrow.set() }
        }

        override func mouseDown(with event: NSEvent) {
            guard let canvas else { return }
            let point = spot(event)
            if canvas.scene.population.canGrab(at: point, settings: canvas.settings) { NSCursor.closedHand.set() }
            hand = CompanionHand(pressing: point, in: canvas.scene, settings: canvas.settings)
        }

        override func mouseDragged(with event: NSEvent) {
            // A creature cannot be carried out of its picture
            let point = spot(event)
            let inside = CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX),
                                 y: min(max(point.y, bounds.minY), bounds.maxY))
            pointerSpot = inside
            hand?.move(to: inside)
        }

        override func mouseUp(with event: NSEvent) {
            guard let canvas else { return }
            canvas.scene.weather.puff(at: spot(event))
            hand?.end(at: spot(event), settings: canvas.settings)
            hand = nil
            NSCursor.arrow.set()
        }

        /// Big creatures need more room, so they are drawn smaller.
        private static func world(for style: InteractiveWallpaper.Style) -> CGSize {
            style == .dragon ? CGSize(width: 720, height: 450) : CGSize(width: 480, height: 300)
        }

        func show(_ settings: InteractiveWallpaper, toys: DeskToys, weather: DeskWeather, animates: Bool) {
            if let canvas, canvas.settings.style == settings.style, canvas.settings.variant == settings.variant {
                canvas.settings = settings
                canvas.scene.population.stock(toys, in: canvas.scene.world)
                let isNew = weather.isOn && weather.kind != canvas.scene.weather.settings.kind
                canvas.scene.weather.set(weather)
                if isNew { Self.letFall(canvas.scene) }
                canvas.needsDisplay = true
            } else {
                born(settings, toys: toys, weather: weather)
            }
            self.animates = animates
            run()
        }

        /// Some time on, so it is snowing rather than about to.
        private static func letFall(_ scene: CompanionScene) {
            for _ in 0..<600 { scene.weather.step(dt: 0.05, world: scene.world) }
        }

        private func born(_ settings: InteractiveWallpaper, toys: DeskToys, weather: DeskWeather) {
            canvas?.removeFromSuperview()
            hand = nil
            let size = room ?? (weather.isOn ? CGSize(width: 760, height: 475) : Self.world(for: settings.style))
            let frame = CGRect(origin: .zero, size: size)
            let scene = CompanionScene(
                population: CompanionPopulation(style: settings.style.isCompanion ? settings.style : nil,
                                                homes: [.init(frame: frame, slot: 0, seed: 7)],
                                                variant: settings.variant),
                world: CompanionWorld(screens: [.init(frame: frame, floorY: size.height - 7)]))
            // Toys and snow lie on the bottom of the picture
            if toys.isOn || weather.isOn { scene.world.furnish(with: WindowSnapshot(windows: [])) }
            scene.population.stock(toys, in: scene.world)
            scene.weather.set(weather)
            if weather.isOn { Self.letFall(scene) }
            // A few seconds on, so they are swimming rather than lined up where they were born
            for _ in 0..<360 {
                scene.population.step(dt: FixedStepClock.step, world: scene.world, settings: settings)
            }
            let canvas = CompanionCanvasView(frame: frame, scene: scene, origin: .zero, settings: settings)
            canvas.wantsLayer = true
            canvas.clears = false
            addSubview(canvas)
            self.canvas = canvas
            needsLayout = true
        }

        override func layout() {
            super.layout()
            guard let canvas, frame.width > 0 else { return }
            // Shrinking the bounds' scale shrinks the drawing with it
            let world = canvas.frame.size
            if isPortrait {
                let view = Self.portrait(of: canvas.scene.population, aspect: frame.height / frame.width)
                setBoundsSize(view.size)
                setBoundsOrigin(CGPoint(x: min(max(0, view.minX), world.width - view.width),
                                        y: min(max(0, view.minY), world.height - view.height)))
                canvas.needsDisplay = true
                return
            }
            let scale = max(frame.width / world.width, frame.height / world.height)
            setBoundsSize(CGSize(width: frame.width / scale, height: frame.height / scale))
            // A wide picture keeps the ground in view when there is one
            let hasGround = !canvas.scene.world.ledges.isEmpty
            setBoundsOrigin(CGPoint(x: (world.width - bounds.width) / 2,
                                    y: (world.height - bounds.height) / (hasGround ? 1 : 2)))
            canvas.needsDisplay = true
        }

        /// The part of the scene around its first creature.
        private static func portrait(of population: CompanionPopulation, aspect: CGFloat) -> CGRect {
            var center = CGPoint.zero
            var width: CGFloat = 120
            if let fox = population.foxes.first {
                center = CGPoint(x: fox.position.x - fox.facing * 14, y: fox.position.y - 8)
            } else if let fish = population.koi?.fish.first {
                center = fish.spine.count > 3 ? fish.spine[3] : fish.position
            } else if let jelly = population.jellyfish?.jellies.first {
                center = CGPoint(x: jelly.position.x - cos(jelly.heading) * 26,
                                 y: jelly.position.y - sin(jelly.heading) * 26)
                width = 150
            } else if let butterfly = population.butterflies?.butterflies.first {
                center = butterfly.position
                width = 95
            } else if let dragon = population.dragons.first {
                center = dragon.spine.count > 5 ? dragon.spine[5] : dragon.position
                width = 230
            }
            let size = CGSize(width: width, height: width * aspect)
            return CGRect(x: center.x - width / 2, y: center.y - size.height / 2, width: width, height: size.height)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            run()
        }

        private func run() {
            guard animates, window != nil else { return stop() }
            guard link == nil else { return }
            let link = displayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func stop() {
            link?.invalidate()
            link = nil
            lastTick = nil
            clock.reset()
        }

        @objc private func tick(_ link: CADisplayLink) {
            let dt = lastTick.map { max(0, link.timestamp - $0) } ?? 0
            lastTick = link.timestamp
            // A closed window keeps its views; do not animate what nobody sees
            guard let canvas, window?.occlusionState.contains(.visible) == true else { return }
            canvas.scene.world.pointer = canvas.settings.followsCursor
                ? pointerSpot.map { pointer.update(to: $0, dt: dt) } : nil
            if pointerSpot == nil { pointer.reset() }
            canvas.scene.step(clock.steps(for: dt), settings: canvas.settings)
            canvas.needsDisplay = true
        }
    }
}
