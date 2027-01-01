import AppKit
import AVFoundation
import ColorSync
import WallpaperCore

extension NSScreen {
    /// Changes when a monitor reconnects; use `displayUUID` to remember a monitor.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Stays the same across reconnects and restarts, unlike the display ID.
    var displayUUID: String? {
        guard let number = displayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// One click-through looping video window per monitor that has a video, or one video spread
/// across all monitors (a panorama). A video may be a scene folder; its loop range and focus
/// point are used. With `effects` on, each window draws through Metal instead of an
/// `AVPlayerLayer` (docs/render-pipeline.md). Writes no system files.
@MainActor
final class Player {
    private struct Output {
        let url: URL
        let window: NSWindow
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
        /// An `AVPlayerLayer`, or an `EffectLayer` while effects are on.
        var layer: CALayer
        var effect: EffectSource?
        /// What `url` resolved to: for a scene, the variant that plays.
        let playback: WallpaperScene.Playback
        var focus: WallpaperScene.Focus? { playback.focus }
        /// Known once loaded; needed only to place a focus point.
        var videoSize: CGSize?
    }

    /// One player drives a layer in every monitor's window, so the slices stay frame-synced
    /// and the video is decoded once.
    private struct Span {
        let url: URL
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
        var effect: EffectSource?
        let playback: WallpaperScene.Playback
        var focus: WallpaperScene.Focus? { playback.focus }
        var videoSize: CGSize?
        var windows: [String: NSWindow] = [:]
    }

    /// A scene's earlier version, still shown while the next one fades in over it.
    private struct Leaving {
        let url: URL
        let displays: Set<String>
        let isSpan: Bool
        let player: AVQueuePlayer
        let close: @MainActor () -> Void
    }

    /// Display UUID to video.
    var videos: [String: URL] = [:] { didSet { apply() } }
    /// Spread across monitors; on those it replaces `videos`.
    var panorama: URL? { didSet { if panorama != oldValue { apply() } } }
    /// The monitors the panorama covers; nil means all.
    var panoramaDisplays: Set<String>? { didSet { if panoramaDisplays != oldValue { apply() } } }
    /// Scene variant kinds to play, best first, such as "night" during the wind-down (#11) or
    /// "dusk" with the sun (#10); scenes without them and plain videos are not touched.
    var preferredVariants: [String] = [] { didSet { if preferredVariants != oldValue { apply() } } }
    private var outputs: [String: Output] = [:]
    private var span: Span?
    private var leaving: [UUID: Leaving] = [:]
    private var lastWindowState: (snapshot: WindowSnapshot, focusedWindow: WindowInfo?, spaceGeneration: Int) = (
        WindowSnapshot(windows: []), nil, 0
    )
    /// Called when `isPlaying` flips (lock, sleep, battery/heat pause, or user pause).
    var onPlayingChange: (() -> Void)?
    /// Called when connected/configured desktop displays or their pause state changes.
    var onDisplaysChange: (() -> Void)?

    /// Looks drawn on every desktop video. Neutral keeps the plain layers, which cost nothing extra;
    /// turning Metal on or off swaps the layers in place, changing effects only redraws.
    var effects = VideoEffects.none {
        didSet {
            guard effects != oldValue else { return }
            let wasMetal = !oldValue.isNeutral || windowEffectsActive || (interactiveEffectsActive && interactive.style.usesMetalShader)
            if wasMetal != usesMetal { return swapLayers() }
            outputs.values.forEach { $0.effect?.effects = effects }
            span?.effect?.effects = effects
        }
    }
    var windowAwareness = WindowAwareness.standard {
        didSet {
            guard windowAwareness != oldValue else { return }
            outputs.values.forEach { $0.effect?.windowAwareness = windowAwareness }
            span?.effect?.windowAwareness = windowAwareness
        }
    }
    var windowEffectsActive = false {
        didSet {
            guard windowEffectsActive != oldValue else { return }
            if !windowEffectsActive {
                lastWindowState = (WindowSnapshot(windows: []), nil, lastWindowState.spaceGeneration + 1)
            }
            let wasMetal = !effects.isNeutral || oldValue || (interactiveEffectsActive && interactive.style.usesMetalShader)
            if wasMetal != usesMetal { return swapLayers() }
            if !windowEffectsActive {
                pushWindows(snapshot: lastWindowState.snapshot, focusedWindow: lastWindowState.focusedWindow,
                            spaceGeneration: lastWindowState.spaceGeneration)
            }
        }
    }
    var interactive = InteractiveWallpaper.standard {
        didSet {
            guard interactive != oldValue else { return }
            let wasMetal = !effects.isNeutral || windowEffectsActive || (interactiveEffectsActive && oldValue.style.usesMetalShader)
            if wasMetal != usesMetal { return swapLayers() }
            outputs.values.forEach {
                $0.effect?.interactive = interactive
                $0.effect?.interactiveEffectsActive = interactiveShaderActive
            }
            span?.effect?.interactive = interactive
            span?.effect?.interactiveEffectsActive = interactiveShaderActive
        }
    }
    var interactiveEffectsActive = false {
        didSet {
            guard interactiveEffectsActive != oldValue else { return }
            let wasMetal = !effects.isNeutral || windowEffectsActive || (oldValue && interactive.style.usesMetalShader)
            if wasMetal != usesMetal { return swapLayers() }
            outputs.values.forEach { $0.effect?.interactiveEffectsActive = interactiveShaderActive }
            span?.effect?.interactiveEffectsActive = interactiveShaderActive
        }
    }
    private var interactiveShaderActive: Bool {
        interactiveEffectsActive && interactive.style.usesMetalShader
    }
    private var usesMetal: Bool {
        !effects.isNeutral || windowEffectsActive || interactiveShaderActive
    }

    /// Made once, when effects are first used.
    private lazy var renderer: FrameRenderer? = {
        let renderer = FrameRenderer()
        if renderer == nil { log("Metal is not available; effects are off") }
        return renderer
    }()

    /// An effect source for a new player, or nil while no Metal effect is active.
    private func makeEffect(_ player: AVQueuePlayer, _ playback: WallpaperScene.Playback, allowZoom: Bool = true) -> EffectSource? {
        guard usesMetal, let renderer else { return nil }
        return EffectSource(player: player, video: playback.video, renderer: renderer, effects: effects,
                            windowAwareness: windowAwareness, windowEffectsActive: windowEffectsActive,
                            interactive: interactive, interactiveEffectsActive: interactiveShaderActive,
                            allowZoom: allowZoom)
    }

    /// Switches every window between the plain layer and the effect layer. The players are kept,
    /// so the videos carry on from where they are instead of starting their loops again.
    private func swapLayers() {
        log("metal \(usesMetal ? "on: effects=\(effects), windows=\(windowEffectsActive), interactive=\(interactiveShaderActive)" : "off")")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (id, var output) in outputs {
            guard let view = output.window.contentView else { continue }
            output.effect?.stop()
            output.layer.removeFromSuperlayer()
            output.effect = makeEffect(output.player, output.playback, allowZoom: true)
            output.layer = output.effect?.makeLayer(in: view, displayID: id) ?? {
                let layer = AVPlayerLayer(player: output.player)
                view.layer?.addSublayer(layer)
                return layer
            }()
            outputs[id] = output
            layOut(output)
        }
        if var span {
            span.effect?.stop()
            span.effect = makeEffect(span.player, span.playback, allowZoom: false)
            for (id, window) in span.windows {
                guard let view = window.contentView else { continue }
                view.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
                if let effect = span.effect {
                    _ = effect.makeLayer(in: view, displayID: id)
                } else {
                    view.layer?.addSublayer(AVPlayerLayer(player: span.player))
                }
            }
            self.span = span
        }
        CATransaction.commit()
        // Places the panorama's new layers.
        if span != nil { apply() }
        if windowEffectsActive {
            pushWindows(snapshot: lastWindowState.snapshot, focusedWindow: lastWindowState.focusedWindow,
                        spaceGeneration: lastWindowState.spaceGeneration)
        }
        updatePlayback()
    }

    func updateWindows(snapshot: WindowSnapshot, focusedWindow: WindowInfo?, spaceGeneration: Int = 0) {
        lastWindowState = (snapshot, focusedWindow, spaceGeneration)
        pushWindows(snapshot: snapshot, focusedWindow: focusedWindow, spaceGeneration: spaceGeneration)
    }

    func triggerDesktopClick(at quartzPoint: CGPoint, displayID: String) {
        guard interactiveShaderActive && isPlaying else { return }
        let displays = displayMetrics()
        outputs[displayID]?.effect?.triggerClick(at: quartzPoint, targetDisplayID: displayID,
                                                displays: displays, spanAll: false)
        span?.effect?.triggerClick(at: quartzPoint, targetDisplayID: displayID,
                                   displays: displays, spanAll: true)
    }

    private func displayMetrics() -> [String: (bounds: CGRect, scale: CGFloat)] {
        var displays: [String: (bounds: CGRect, scale: CGFloat)] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, let number = screen.displayID else { continue }
            displays[id] = (CGDisplayBounds(number), screen.backingScaleFactor)
        }
        return displays
    }

    private func pushWindows(snapshot: WindowSnapshot, focusedWindow: WindowInfo?, spaceGeneration: Int) {
        let displays = displayMetrics()
        outputs.values.forEach {
            $0.effect?.updateWindows(snapshot: snapshot, focusedWindow: focusedWindow,
                                     displays: displays, settings: windowAwareness, active: windowEffectsActive,
                                     spaceGeneration: spaceGeneration)
        }
        span?.effect?.updateWindows(snapshot: snapshot, focusedWindow: focusedWindow,
                                    displays: displays, settings: windowAwareness, active: windowEffectsActive,
                                    spaceGeneration: spaceGeneration)
    }

    private func close(_ output: Output) {
        output.player.pause()
        output.effect?.stop()
        output.window.close()
    }
    /// Playback resumes only when every reason has cleared (e.g. unlock while displays still sleep).
    private var pauseReasons: Set<String> = []
    var isPlaying: Bool { pauseReasons.isEmpty }
    /// Monitors the user paused one by one; the others keep playing. Not used by a panorama.
    var pausedDisplays: Set<String> = [] { didSet { updatePlayback() } }
    private(set) var isPausedByUser = false
    /// Monitors hidden behind full-screen windows; nobody can see them play.
    var coveredDisplays: Set<String> = [] {
        didSet {
            guard coveredDisplays != oldValue else { return }
            log("covered displays: \(coveredDisplays.sorted())")
            updatePlayback()
        }
    }

    private func shouldPlay(_ id: String) -> Bool {
        isPlaying && !pausedDisplays.contains(id) && !coveredDisplays.contains(id)
    }

    /// A panorama stops only when every monitor showing it is hidden.
    private var spanShouldPlay: Bool {
        guard let span else { return false }
        return isPlaying && !span.windows.keys.allSatisfy { coveredDisplays.contains($0) }
    }

    var activeDisplayIDs: Set<String> {
        Set(outputs.keys).union(span.map { Array($0.windows.keys) } ?? [])
    }

    var pausedOrHiddenDisplays: Set<String> {
        var result: Set<String> = []
        for id in outputs.keys where !shouldPlay(id) { result.insert(id) }
        if let span {
            for id in span.windows.keys where !spanShouldPlay || coveredDisplays.contains(id) {
                result.insert(id)
            }
        }
        return result
    }

    private func updatePlayback() {
        for (id, output) in outputs {
            shouldPlay(id) ? output.player.play() : output.player.pause()
            output.effect?.isPaused = !shouldPlay(id)
        }
        if let span {
            spanShouldPlay ? span.player.play() : span.player.pause()
            span.effect?.isPaused = !spanShouldPlay
        }
        for old in leaving.values {
            (old.isSpan ? spanShouldPlay : old.displays.allSatisfy(shouldPlay)) ? old.player.play() : old.player.pause()
        }
        onDisplaysChange?()
    }

    /// Matches the windows to the connected monitors. Unchanged videos keep playing.
    func apply() {
        var spanned: Set<String> = []
        let spanPlayback = panorama.flatMap { playback(of: $0, for: "the panorama") }
        if spanPlayback != nil {
            let connected = NSScreen.screens.compactMap(\.displayUUID)
            spanned = Set(connected.filter { panoramaDisplays?.contains($0) ?? true })
        }
        if let panorama, let spanPlayback, !spanned.isEmpty {
            applySpan(panorama, spanPlayback, on: spanned)
        } else {
            closeSpan()
        }

        var wanted: [String: (screen: NSScreen, url: URL, playback: WallpaperScene.Playback)] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, !spanned.contains(id), let url = videos[id],
                  let playback = playback(of: url, for: screen.localizedName) else { continue }
            wanted[id] = (screen, url, playback)
        }

        // A fade ends early when its scene is no longer wanted there
        for (key, old) in leaving where old.isSpan
            ? span?.url != old.url || !old.displays.isSubset(of: spanned) : old.displays.contains(where: { wanted[$0]?.url != old.url }) {
            leaving.removeValue(forKey: key)?.close()
        }
        var replaced: [String: Output] = [:]
        for (id, output) in outputs where wanted[id]?.url != output.url || wanted[id]?.playback != output.playback {
            // Another version of the same scene fades in over this one
            if wanted[id]?.url == output.url { replaced[id] = output } else { close(output) }
            outputs[id] = nil
        }
        for (id, target) in wanted {
            if let output = outputs[id] {
                output.window.setFrame(target.screen.frame, display: true)
                if let effectLayer = output.layer as? EffectLayer {
                    effectLayer.contentsScale = target.screen.backingScaleFactor
                }
                layOut(output)
            } else {
                let output = makeOutput(target.url, target.playback, on: target.screen, displayID: id, playing: shouldPlay(id))
                outputs[id] = output
                if let old = replaced[id] {
                    fadeIn([output.window], output.player, over: Leaving(
                        url: old.url, displays: [id], isSpan: false, player: old.player) { [weak self] in self?.close(old) })
                }
                log("playing \(target.playback.video.lastPathComponent) on \(target.screen.localizedName)")
                loadSize(target.playback) { [weak self] size in
                    guard let self, var output = outputs[id], output.playback == target.playback else { return }
                    output.videoSize = size
                    outputs[id] = output
                    layOut(output)
                }
            }
        }
        if windowEffectsActive {
            pushWindows(snapshot: lastWindowState.snapshot, focusedWindow: lastWindowState.focusedWindow,
                        spaceGeneration: lastWindowState.spaceGeneration)
        }
        onDisplaysChange?()
        log("showing \(outputs.count) window(s)")
    }

    /// What a video or scene folder plays, or nil (logged) when it cannot play.
    private func playback(of url: URL, for place: String) -> WallpaperScene.Playback? {
        do {
            let playback = try WallpaperScene.Playback.of(url, preferring: preferredVariants)
            guard FileManager.default.fileExists(atPath: playback.video.path) else {
                log("missing video for \(place): \(playback.video.path)")
                return nil
            }
            return playback
        } catch {
            log("cannot play \(url.lastPathComponent) on \(place): \(error)")
            return nil
        }
    }

    /// Loads the picture size only when a focus point needs it.
    private func loadSize(_ playback: WallpaperScene.Playback, then use: @escaping @MainActor (CGSize) -> Void) {
        guard playback.focus != nil else { return }
        let video = playback.video
        Task { @MainActor in
            if let size = await SceneMedia.pictureSize(video) { use(size) }
        }
    }

    /// Fills the window. Without a focus point (or before the size is known) the layer centres the
    /// video itself; with one, the layer is sized to the video and moved.
    private func layOut(_ output: Output) {
        let bounds = CGRect(origin: .zero, size: output.window.frame.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let focus = output.focus, let size = output.videoSize {
            let frame = Panorama.fillFrame(video: size, in: bounds, focus: focus)
            place(output.layer, frame: frame, gravity: .resize)
            log("focus (\(focus.x), \(focus.y)) on \(output.url.lastPathComponent): video at \(frame)")
        } else {
            place(output.layer, frame: bounds, gravity: .resizeAspectFill)
        }
        CATransaction.commit()
    }

    private func applySpan(_ url: URL, _ playback: WallpaperScene.Playback, on ids: Set<String>) {
        var replaced: Span?
        if span?.url != url || span?.playback != playback {
            if span?.url == url { replaced = span } else { closeSpan() }
            let (player, looper) = makePlayer(playback)
            span = Span(url: url, player: player, looper: looper, effect: makeEffect(player, playback, allowZoom: false), playback: playback)
            loadSize(playback) { [weak self] size in
                guard let self, self.span?.playback == playback else { return }
                self.span?.videoSize = size
                self.apply()
            }
        }
        guard var span else { return }
        let screens = NSScreen.screens.compactMap { screen in
            screen.displayUUID.flatMap { ids.contains($0) ? ($0, screen) : nil }
        }
        let union = Panorama.union(screens.map(\.1.frame))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (id, screen) in screens {
            let window = span.windows[id] ?? makeWindow(on: screen)
            if span.windows[id] == nil {
                let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.wantsLayer = true
                view.layer?.backgroundColor = .black
                window.contentView = view
                if let effect = span.effect {
                    _ = effect.makeLayer(in: view, displayID: id)
                } else {
                    view.layer?.addSublayer(AVPlayerLayer(player: span.player))
                }
                window.orderFront(nil)
                span.windows[id] = window
            }
            window.setFrame(screen.frame, display: false)
            guard let layer = window.contentView?.layer?.sublayers?.first else { continue }
            if let effectLayer = layer as? EffectLayer {
                effectLayer.contentsScale = screen.backingScaleFactor
            }
            if let focus = span.focus, let size = span.videoSize {
                // The focus is placed in the whole span, then each window shows its part.
                let frame = Panorama.fillFrame(video: size, in: union, focus: focus)
                place(layer, frame: frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY), gravity: .resize)
            } else {
                place(layer, frame: Panorama.layerFrame(for: screen.frame, in: union), gravity: .resizeAspectFill)
            }
        }
        CATransaction.commit()
        for (id, window) in span.windows where !screens.contains(where: { $0.0 == id }) {
            if let view = window.contentView { span.effect?.removeLayer(in: view) }
            window.close()
            span.windows[id] = nil
        }
        self.span = span
        if let replaced {
            fadeIn(Array(span.windows.values), span.player, over: Leaving(
                url: url, displays: Set(replaced.windows.keys), isSpan: true, player: replaced.player) { [weak self] in self?.close(replaced) })
        }
        updatePlayback()
        log("spanning \(url.lastPathComponent) across \(span.windows.count) window(s), \(Int(union.width)) x \(Int(union.height))")
    }

    private func closeSpan() {
        if let span { close(span) }
        span = nil
    }

    private func close(_ span: Span) {
        span.player.pause()
        span.effect?.stop()
        span.windows.values.forEach { $0.close() }
    }

    static let fadeTime = 2.5

    /// Shows new windows over the ones they replace once their video has a picture, so nothing
    /// flashes black, then closes the old ones.
    private func fadeIn(_ windows: [NSWindow], _ player: AVPlayer, over old: Leaving) {
        let key = UUID()
        leaving[key] = old
        windows.forEach { $0.alphaValue = 0 }
        Task { @MainActor in
            for _ in 0..<50 where player.currentItem?.status != .readyToPlay { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(300))
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.fadeTime
                windows.forEach { $0.animator().alphaValue = 1 }
            }, completionHandler: nil)
            try? await Task.sleep(for: .seconds(Self.fadeTime + 0.1))
            windows.forEach { $0.alphaValue = 1 }
            leaving.removeValue(forKey: key)?.close()
        }
    }

    private func makeWindow(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        return window
    }

    private func makePlayer(_ playback: WallpaperScene.Playback) -> (AVQueuePlayer, AVPlayerLooper) {
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        let item = AVPlayerItem(url: playback.video)
        // A scene's loop range; the looper clamps it to the video's length.
        guard let loop = playback.loop else { return (player, AVPlayerLooper(player: player, templateItem: item)) }
        let range = CMTimeRange(start: CMTime(seconds: loop.start, preferredTimescale: 600),
                                end: CMTime(seconds: loop.end, preferredTimescale: 600))
        return (player, AVPlayerLooper(player: player, templateItem: item, timeRange: range))
    }

    private func makeOutput(_ url: URL, _ playback: WallpaperScene.Playback, on screen: NSScreen,
                            displayID: String, playing: Bool) -> Output {
        let window = makeWindow(on: screen)
        let (player, looper) = makePlayer(playback)
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = .black
        window.contentView = view
        let effect = makeEffect(player, playback)
        let layer: CALayer
        if let effect {
            layer = effect.makeLayer(in: view, displayID: displayID)
            effect.isPaused = !playing
        } else {
            layer = AVPlayerLayer(player: player)
            view.layer?.addSublayer(layer)
        }
        window.orderFront(nil)

        let output = Output(url: url, window: window, player: player, looper: looper, layer: layer, effect: effect,
                            playback: playback)
        layOut(output)
        if playing { player.play() }
        return output
    }

    func set(_ reason: String, paused: Bool) {
        guard pauseReasons.contains(reason) != paused else { return }
        let wasPlaying = isPlaying
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        if reason == "user" { isPausedByUser = paused }
        updatePlayback()
        log("\(reason) \(paused ? "began" : "ended"); playing=\(isPlaying)")
        if isPlaying != wasPlaying { onPlayingChange?() }
    }

    /// Pauses for lock, screen saver and display sleep, and follows monitor changes.
    func observeSystem() {
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, "com.apple.screenIsLocked", "lock", paused: true)
        observe(distributed, "com.apple.screenIsUnlocked", "lock", paused: false)
        observe(distributed, "com.apple.screensaver.didstart", "screensaver", paused: true)
        observe(distributed, "com.apple.screensaver.didstop", "screensaver", paused: false)
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue, "display-sleep", paused: true)
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue, "display-sleep", paused: false)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.apply() } }
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ reason: String, paused: Bool) {
        center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(reason, paused: paused) }
        }
    }

    func log(_ message: String) {
        print("\(Date().ISO8601Format()) \(message)")
        fflush(stdout)
    }
}
