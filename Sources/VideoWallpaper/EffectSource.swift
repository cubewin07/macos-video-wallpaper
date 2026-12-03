import AppKit
import AVFoundation
import QuartzCore
import WallpaperCore

/// A Metal layer that stands in for `AVPlayerLayer` while effects are on. It always covers its
/// view; `videoFrame` and `fillsFrame` say where the picture goes, as `frame` and `videoGravity`
/// would on an `AVPlayerLayer`.
final class EffectLayer: CAMetalLayer {
    var videoFrame: CGRect = .zero
    /// True: the picture is centred and cropped to fill `videoFrame` (`.resizeAspectFill`).
    /// False: `videoFrame` already has the picture's shape (`.resize`).
    var fillsFrame = true

    /// Where the picture goes in the drawable, in pixels from the top left.
    func pixelRect(for picture: CGSize) -> CGRect {
        let rect = fillsFrame ? Panorama.fillFrame(video: picture, in: videoFrame, focus: .center) : videoFrame
        return FrameRenderer.pixelRect(rect, viewHeight: bounds.height, scale: contentsScale)
    }
}

/// Puts a video where an `AVPlayerLayer` would be, whichever kind of layer shows it.
@MainActor
func place(_ layer: CALayer, frame: CGRect, gravity: AVLayerVideoGravity) {
    if let layer = layer as? AVPlayerLayer {
        layer.videoGravity = gravity
        layer.frame = frame
    } else if let layer = layer as? EffectLayer, let bounds = layer.superlayer?.bounds {
        layer.videoFrame = frame
        layer.fillsFrame = gravity != .resize
        layer.frame = bounds
        layer.drawableSize = CGSize(width: bounds.width * layer.contentsScale, height: bounds.height * layer.contentsScale)
    }
}

/// Draws one looping player's frames with `VideoEffects` into one or more `EffectLayer`s (one per
/// window, so a panorama stays in step), on each screen refresh that has a new frame. Used only
/// while effects are on; otherwise the player keeps its `AVPlayerLayer`s (docs/render-pipeline.md).
@MainActor
final class EffectSource: NSObject {
    private let player: AVQueuePlayer
    private let renderer: FrameRenderer
    /// An output can belong to one item only, and the looper plays copies of the template item,
    /// made once the file has loaded. Each copy gets its output while it waits in the queue, so
    /// its first frames are ready when the loop comes round. The looper reuses its copies, so this
    /// stays small; holding the items also keeps their identifiers from being reused.
    private var outputs: [ObjectIdentifier: (item: AVPlayerItem, output: AVPlayerItemVideoOutput)] = [:]
    private var layers: [EffectLayer] = []
    private var link: CADisplayLink?
    private var lastFrame: CVPixelBuffer?

    var effects: VideoEffects { didSet { if effects != oldValue { redraw() } } }
    /// Stops the refresh callbacks while the video is paused; the last frame stays on screen.
    var isPaused = false { didSet { link?.isPaused = isPaused } }

    init(player: AVQueuePlayer, renderer: FrameRenderer, effects: VideoEffects) {
        self.player = player
        self.renderer = renderer
        self.effects = effects
        super.init()
    }

    private func output(for item: AVPlayerItem) -> AVPlayerItemVideoOutput {
        if let known = outputs[ObjectIdentifier(item)] { return known.output }
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: FrameRenderer.pixelFormat,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        item.add(output)
        outputs[ObjectIdentifier(item)] = (item, output)
        return output
    }

    /// A layer for `view`'s window; place it with `place(_:frame:gravity:)`.
    func makeLayer(in view: NSView) -> EffectLayer {
        let layer = EffectLayer()
        layer.device = renderer.device
        layer.pixelFormat = .bgra8Unorm
        layer.contentsScale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        layer.backgroundColor = .black
        view.layer?.addSublayer(layer)
        layers.append(layer)
        if link == nil {
            let link = view.displayLink(target: self, selector: #selector(tick))
            // Videos have at most 60 new frames a second; a 120 or 144 Hz monitor would call twice as often for nothing.
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            link.isPaused = isPaused
            self.link = link
        }
        return layer
    }

    func stop() {
        link?.invalidate()
        link = nil
        for (item, output) in outputs.values { item.remove(output) }
        outputs = [:]
        layers.forEach { $0.removeFromSuperlayer() }
        layers = []
        lastFrame = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        // An output added to an item that is already playing has no frames for a moment, which
        // would hold the last picture at every loop point.
        for queued in player.items() { _ = output(for: queued) }
        guard let item = player.currentItem else { return }
        let output = output(for: item)
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let frame = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) else { return }
        lastFrame = frame
        draw(frame)
    }

    /// Shows a changed effect at once, even while paused.
    private func redraw() {
        if let lastFrame { draw(lastFrame) }
    }

    private func draw(_ frame: CVPixelBuffer) {
        guard let commands = renderer.queue.makeCommandBuffer() else { return }
        let picture = CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame))
        var drawables: [CAMetalDrawable] = []
        for layer in layers where layer.drawableSize.width > 0 {
            guard let drawable = layer.nextDrawable() else { continue }
            if renderer.encode(frame, into: drawable.texture, videoRect: layer.pixelRect(for: picture),
                               effects: effects, commands: commands) {
                drawables.append(drawable)
            }
        }
        drawables.forEach { commands.present($0) }
        commands.commit()
    }
}
