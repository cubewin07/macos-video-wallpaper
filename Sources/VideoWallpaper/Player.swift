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
/// point are used. Writes no system files.
@MainActor
final class Player {
    private struct Output {
        let url: URL
        let window: NSWindow
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
        let layer: AVPlayerLayer
        let focus: WallpaperScene.Focus?
        /// Known once loaded; needed only to place a focus point.
        var videoSize: CGSize?
    }

    /// One player drives a layer in every monitor's window, so the slices stay frame-synced
    /// and the video is decoded once.
    private struct Span {
        let url: URL
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
        let focus: WallpaperScene.Focus?
        var videoSize: CGSize?
        var windows: [String: NSWindow] = [:]
    }

    /// Display UUID to video.
    var videos: [String: URL] = [:] { didSet { apply() } }
    /// Spread across monitors; on those it replaces `videos`.
    var panorama: URL? { didSet { if panorama != oldValue { apply() } } }
    /// The monitors the panorama covers; nil means all.
    var panoramaDisplays: Set<String>? { didSet { if panoramaDisplays != oldValue { apply() } } }
    private var outputs: [String: Output] = [:]
    private var span: Span?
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

    private func updatePlayback() {
        for (id, output) in outputs { shouldPlay(id) ? output.player.play() : output.player.pause() }
        if let span { spanShouldPlay ? span.player.play() : span.player.pause() }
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

        for (id, output) in outputs where wanted[id]?.url != output.url {
            output.player.pause()
            output.window.close()
            outputs[id] = nil
        }
        for (id, target) in wanted {
            if let output = outputs[id] {
                output.window.setFrame(target.screen.frame, display: true)
                layOut(output)
            } else {
                outputs[id] = makeOutput(target.url, target.playback, on: target.screen, playing: shouldPlay(id))
                loadSize(target.playback) { [weak self] size in
                    guard let self, var output = outputs[id], output.url == target.url else { return }
                    output.videoSize = size
                    outputs[id] = output
                    layOut(output)
                }
            }
        }
        log("showing \(outputs.count) window(s)")
    }

    /// What a video or scene folder plays, or nil (logged) when it cannot play.
    private func playback(of url: URL, for place: String) -> WallpaperScene.Playback? {
        do {
            let playback = try WallpaperScene.Playback.of(url)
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
            output.layer.videoGravity = .resize
            output.layer.frame = Panorama.fillFrame(video: size, in: bounds, focus: focus)
            log("focus (\(focus.x), \(focus.y)) on \(output.url.lastPathComponent): layer \(output.layer.frame)")
        } else {
            output.layer.videoGravity = .resizeAspectFill
            output.layer.frame = bounds
        }
        CATransaction.commit()
    }

    private func applySpan(_ url: URL, _ playback: WallpaperScene.Playback, on ids: Set<String>) {
        if span?.url != url {
            closeSpan()
            let (player, looper) = makePlayer(playback)
            span = Span(url: url, player: player, looper: looper, focus: playback.focus)
            loadSize(playback) { [weak self] size in
                guard let self, self.span?.url == url else { return }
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
                let layer = AVPlayerLayer(player: span.player)
                layer.videoGravity = .resizeAspectFill
                view.layer?.addSublayer(layer)
                window.contentView = view
                window.orderFront(nil)
                span.windows[id] = window
            }
            window.setFrame(screen.frame, display: false)
            guard let layer = window.contentView?.layer?.sublayers?.first as? AVPlayerLayer else { continue }
            if let focus = span.focus, let size = span.videoSize {
                // The focus is placed in the whole span, then each window shows its part.
                let frame = Panorama.fillFrame(video: size, in: union, focus: focus)
                layer.videoGravity = .resize
                layer.frame = frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
            } else {
                layer.videoGravity = .resizeAspectFill
                layer.frame = Panorama.layerFrame(for: screen.frame, in: union)
            }
        }
        CATransaction.commit()
        for (id, window) in span.windows where !screens.contains(where: { $0.0 == id }) {
            window.close()
            span.windows[id] = nil
        }
        self.span = span
        updatePlayback()
        log("spanning \(url.lastPathComponent) across \(span.windows.count) window(s), \(Int(union.width)) x \(Int(union.height))")
    }

    private func closeSpan() {
        guard let span else { return }
        span.player.pause()
        span.windows.values.forEach { $0.close() }
        self.span = nil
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

    private func makeOutput(_ url: URL, _ playback: WallpaperScene.Playback, on screen: NSScreen, playing: Bool) -> Output {
        let window = makeWindow(on: screen)
        let (player, looper) = makePlayer(playback)
        let layer = AVPlayerLayer(player: player)
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = .black
        view.layer?.addSublayer(layer)
        window.contentView = view
        window.orderFront(nil)

        let output = Output(url: url, window: window, player: player, looper: looper, layer: layer, focus: playback.focus)
        layOut(output)
        if playing { player.play() }
        return output
    }

    func set(_ reason: String, paused: Bool) {
        guard pauseReasons.contains(reason) != paused else { return }
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        if reason == "user" { isPausedByUser = paused }
        updatePlayback()
        log("\(reason) \(paused ? "began" : "ended"); playing=\(isPlaying)")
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
