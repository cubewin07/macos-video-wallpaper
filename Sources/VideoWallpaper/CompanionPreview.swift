import AppKit
import SwiftUI
import WallpaperCore

/// A companion living in a small world of its own, drawn by the desktop's own code and shrunk to fit.
struct CompanionPreview: NSViewRepresentable {
    let style: InteractiveWallpaper.Style
    var variant: Int?
    var energy = InteractiveWallpaper.standard.strength
    var size = InteractiveWallpaper.standard.size
    var animates = false

    func makeNSView(context: Context) -> PreviewView { PreviewView() }

    func updateNSView(_ view: PreviewView, context: Context) {
        let settings = InteractiveWallpaper(isOn: true, style: style, strength: energy, size: size, variant: variant)
        view.show(settings, animates: animates && !context.environment.accessibilityReduceMotion)
    }

    static func dismantleNSView(_ view: PreviewView, coordinator: ()) { view.stop() }

    final class PreviewView: NSView {
        private var canvas: CompanionCanvasView?
        private var link: CADisplayLink?
        private var lastTick: CFTimeInterval?
        private var clock = FixedStepClock()
        private var animates = false

        override var isFlipped: Bool { true }
        /// The card behind takes the click.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        /// Big creatures need more room, so they are drawn smaller.
        private static func world(for style: InteractiveWallpaper.Style) -> CGSize {
            style == .dragon ? CGSize(width: 720, height: 450) : CGSize(width: 480, height: 300)
        }

        func show(_ settings: InteractiveWallpaper, animates: Bool) {
            if let canvas, canvas.settings.style == settings.style, canvas.settings.variant == settings.variant {
                canvas.settings = settings
                canvas.needsDisplay = true
            } else {
                born(settings)
            }
            self.animates = animates
            run()
        }

        private func born(_ settings: InteractiveWallpaper) {
            canvas?.removeFromSuperview()
            let size = Self.world(for: settings.style)
            let frame = CGRect(origin: .zero, size: size)
            let scene = CompanionScene(
                population: CompanionPopulation(style: settings.style, homes: [.init(frame: frame, slot: 0, seed: 7)],
                                                variant: settings.variant),
                world: CompanionWorld(bounds: size))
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
            let scale = max(frame.width / world.width, frame.height / world.height)
            setBoundsSize(CGSize(width: frame.width / scale, height: frame.height / scale))
            setBoundsOrigin(CGPoint(x: (world.width - bounds.width) / 2, y: (world.height - bounds.height) / 2))
            canvas.needsDisplay = true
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
            for _ in 0..<clock.steps(for: dt) {
                canvas.scene.population.step(dt: FixedStepClock.step, world: canvas.scene.world,
                                             settings: canvas.settings)
            }
            canvas.needsDisplay = true
        }
    }
}
