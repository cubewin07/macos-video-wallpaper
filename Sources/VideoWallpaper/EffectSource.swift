import AppKit
import AVFoundation
import QuartzCore
import WallpaperCore

/// A Metal layer that stands in for `AVPlayerLayer` while effects are on. It always covers its
/// view; `videoFrame` and `fillsFrame` say where the picture goes, as `frame` and `videoGravity`
/// would on an `AVPlayerLayer`.
final class EffectLayer: CAMetalLayer {
    var displayID: String = ""
    /// The view whose window shows this layer.
    weak var host: NSView?
    var videoFrame: CGRect = .zero
    /// True: the picture is centred and cropped to fill `videoFrame` (`.resizeAspectFill`).
    /// False: `videoFrame` already has the picture's shape (`.resize`).
    var fillsFrame = true
    var windowEffect: WindowEffect = .none
    var interactiveEffect: InteractiveEffect = .none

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
    private var reactions: [String: WindowReaction] = [:]
    private var simulations: [String: InteractiveSimulation] = [:]
    private var link: CADisplayLink?
    private weak var linkHost: NSView?
    /// How to turn the stored frames; nil until the file has told, and nothing is drawn before.
    private var orientation: VideoOrientation?
    /// A layer has nothing on it yet. Paused or not, it gets a frame before the refreshes stop.
    private var needsFrame = true
    private var lastFrame: CVPixelBuffer?
    private var lastTick: CFTimeInterval?

    var effects: VideoEffects { didSet { if effects != oldValue { redraw() } } }
    var windowAwareness: WindowAwareness = .standard {
        didSet {
            guard windowAwareness != oldValue, windowEffectsActive else { return }
            if isPaused {
                var changed = false
                for layer in layers where !layer.displayID.isEmpty {
                    guard var reaction = reactions[layer.displayID] else { continue }
                    let next = reaction.snap(settings: windowAwareness, allowZoom: allowZoom)
                    reactions[layer.displayID] = reaction
                    if next != layer.windowEffect {
                        layer.windowEffect = next
                        changed = true
                    }
                }
                if changed { redraw() }
            }
        }
    }
    var windowEffectsActive = false
    var interactive: InteractiveWallpaper = .standard
    var interactiveEffectsActive = false {
        didSet {
            guard interactiveEffectsActive != oldValue, !interactiveEffectsActive else { return }
            simulations = [:]
            var changed = false
            for layer in layers where !layer.interactiveEffect.isEmpty {
                layer.interactiveEffect = .none
                changed = true
            }
            if changed { redraw() }
        }
    }
    /// Disabled on spanned panoramas so per-display zoom cannot misalign bezel seams.
    var allowZoom = true
    /// Stops the refresh callbacks while the video is paused; the last frame stays on screen.
    var isPaused = false {
        didSet {
            if isPaused {
                lastTick = nil
                if !simulations.isEmpty || layers.contains(where: { !$0.interactiveEffect.isEmpty }) {
                    simulations = [:]
                    for layer in layers where !layer.interactiveEffect.isEmpty {
                        layer.interactiveEffect = .none
                    }
                    redraw()
                }
            }
            updateLink()
        }
    }

    init(player: AVQueuePlayer, video: URL, renderer: FrameRenderer, effects: VideoEffects,
         windowAwareness: WindowAwareness = .standard, windowEffectsActive: Bool = false,
         interactive: InteractiveWallpaper = .standard, interactiveEffectsActive: Bool = false,
         allowZoom: Bool = true) {
        self.player = player
        self.renderer = renderer
        self.effects = effects
        self.windowAwareness = windowAwareness
        self.windowEffectsActive = windowEffectsActive
        self.interactive = interactive
        self.interactiveEffectsActive = interactiveEffectsActive
        self.allowZoom = allowZoom
        super.init()
        Task { [weak self] in
            let track = try? await AVURLAsset(url: video).loadTracks(withMediaType: .video).first
            let transform = try? await track?.load(.preferredTransform)
            self?.orientation = transform.map { VideoOrientation($0) } ?? .upright
        }
    }

    private func updateLink() { link?.isPaused = isPaused && !needsFrame }

    /// The refresh callbacks come from one window's monitor, and stop with it.
    private func startLink(on view: NSView) {
        link?.invalidate()
        let link = view.displayLink(target: self, selector: #selector(tick))
        // Videos have at most 60 new frames a second; a 120 or 144 Hz monitor would call twice as often for nothing.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
        linkHost = view
        updateLink()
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
    func makeLayer(in view: NSView, displayID: String = "") -> EffectLayer {
        let layer = EffectLayer()
        layer.displayID = displayID
        layer.device = renderer.device
        layer.pixelFormat = .bgra8Unorm
        layer.contentsScale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        // What macOS tags HD video as, so colours stay the same when effects take over
        if #available(macOS 15.0, *) {
            layer.colorspace = CGColorSpace(name: CGColorSpace.coreMedia709)
        } else {
            layer.colorspace = CGColorSpace(name: CGColorSpace.itur_709)
        }
        layer.backgroundColor = .black
        layer.host = view
        view.layer?.addSublayer(layer)
        layers.append(layer)
        needsFrame = true
        if link == nil { startLink(on: view) } else { updateLink() }
        return layer
    }

    /// Before a panorama's window closes: the other windows carry on without it.
    func removeLayer(in view: NSView) {
        for layer in layers where layer.host === view { layer.removeFromSuperlayer() }
        layers.removeAll { $0.host === view || $0.host == nil }
        if linkHost === view, let next = layers.first?.host { startLink(on: next) }
    }

    func updateWindows(
        snapshot: WindowSnapshot,
        focusedWindow: WindowInfo?,
        displays: [String: (bounds: CGRect, scale: CGFloat)],
        settings: WindowAwareness,
        active: Bool,
        spaceGeneration: Int = 0
    ) {
        windowAwareness = settings
        windowEffectsActive = active
        guard active else {
            reactions = [:]
            var changed = false
            for layer in layers where layer.windowEffect != .none {
                layer.windowEffect = .none
                changed = true
            }
            if changed { redraw() }
            return
        }
        var changed = false
        for layer in layers where !layer.displayID.isEmpty {
            guard let info = displays[layer.displayID] else { continue }
            var reaction = reactions[layer.displayID] ?? WindowReaction()
            reaction.update(snapshot: snapshot, focusedWindow: focusedWindow,
                            displayBounds: info.bounds, scale: info.scale, settings: settings,
                            spaceGeneration: spaceGeneration)
            if isPaused {
                let next = reaction.snap(settings: settings, allowZoom: allowZoom)
                if next != layer.windowEffect {
                    layer.windowEffect = next
                    changed = true
                }
            }
            reactions[layer.displayID] = reaction
        }
        if changed { redraw() }
    }

    func triggerClick(
        at quartzPoint: CGPoint,
        targetDisplayID: String,
        displays: [String: (bounds: CGRect, scale: CGFloat)],
        spanAll: Bool
    ) {
        guard interactiveEffectsActive && !isPaused else { return }
        let margin = CGFloat(min(600, max(140, interactive.size)))
        for layer in layers where !layer.displayID.isEmpty {
            if !spanAll && layer.displayID != targetDisplayID { continue }
            guard let info = displays[layer.displayID] else { continue }
            if spanAll && !info.bounds.insetBy(dx: -margin, dy: -margin).contains(quartzPoint) { continue }
            let localPx = WindowAwareness.localPixelPoint(quartzPoint, on: info.bounds, scale: info.scale)
            var sim = simulations[layer.displayID] ?? InteractiveSimulation()
            sim.trigger(at: localPx)
            simulations[layer.displayID] = sim
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        linkHost = nil
        lastTick = nil
        for (item, output) in outputs.values { item.remove(output) }
        outputs = [:]
        layers.forEach { $0.removeFromSuperlayer() }
        layers = []
        reactions = [:]
        simulations = [:]
        lastFrame = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick.map { max(0, link.timestamp - $0) } ?? 0
        lastTick = isPaused ? nil : link.timestamp

        var effectChanged = false
        if windowEffectsActive, !isPaused {
            for layer in layers where !layer.displayID.isEmpty {
                guard var reaction = reactions[layer.displayID] else { continue }
                let next = reaction.step(dt: dt, settings: windowAwareness, allowZoom: allowZoom)
                reactions[layer.displayID] = reaction
                if next != layer.windowEffect {
                    layer.windowEffect = next
                    effectChanged = true
                }
            }
        }
        if interactiveEffectsActive, !isPaused {
            for layer in layers where !layer.displayID.isEmpty {
                if var sim = simulations[layer.displayID] {
                    let next = sim.step(dt: dt, settings: interactive, scale: layer.contentsScale)
                    simulations[layer.displayID] = sim.hasActiveImpulses ? sim : nil
                    if next != layer.interactiveEffect {
                        layer.interactiveEffect = next
                        effectChanged = true
                    }
                } else if !layer.interactiveEffect.isEmpty {
                    layer.interactiveEffect = .none
                    effectChanged = true
                }
            }
        }

        // An output added to an item that is already playing has no frames for a moment, which
        // would hold the last picture at every loop point.
        for queued in player.items() { _ = output(for: queued) }
        if let item = player.currentItem {
            let output = output(for: item)
            let time = output.itemTime(forHostTime: CACurrentMediaTime())
            if output.hasNewPixelBuffer(forItemTime: time),
               let frame = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                lastFrame = frame
                draw(frame)
                return
            }
        }
        if effectChanged || needsFrame, let lastFrame {
            draw(lastFrame)
        }
    }

    /// Shows a changed effect at once, even while paused.
    private func redraw() {
        if let lastFrame { draw(lastFrame) }
    }

    private func draw(_ frame: CVPixelBuffer) {
        guard let orientation, let commands = renderer.queue.makeCommandBuffer() else { return }
        let picture = orientation.shownSize(CGSize(width: CVPixelBufferGetWidth(frame),
                                                   height: CVPixelBufferGetHeight(frame)))
        var drawables: [CAMetalDrawable] = []
        for layer in layers where layer.drawableSize.width > 0 {
            guard let drawable = layer.nextDrawable() else { continue }
            if renderer.encode(frame, into: drawable.texture, videoRect: layer.pixelRect(for: picture),
                               effects: effects, windowEffect: layer.windowEffect,
                               interactiveEffect: layer.interactiveEffect,
                               orientation: orientation, commands: commands) {
                drawables.append(drawable)
            }
        }
        drawables.forEach { commands.present($0) }
        commands.commit()
        if needsFrame, !layers.isEmpty, drawables.count == layers.count {
            needsFrame = false
            updateLink()
        }
    }
}
