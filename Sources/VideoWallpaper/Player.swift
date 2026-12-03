import AppKit
import AVFoundation
import ColorSync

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

/// One click-through looping video window per monitor that has a video. Writes no system files.
@MainActor
final class Player {
    private struct Output {
        let url: URL
        let window: NSWindow
        let player: AVQueuePlayer
        let looper: AVPlayerLooper
    }

    /// Display UUID to video.
    var videos: [String: URL] = [:] { didSet { apply() } }
    private var outputs: [String: Output] = [:]
    /// Playback resumes only when every reason has cleared (e.g. unlock while displays still sleep).
    private var pauseReasons: Set<String> = []
    var isPlaying: Bool { pauseReasons.isEmpty }
    /// Monitors the user paused one by one; the others keep playing.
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

    private func updatePlayback() {
        for (id, output) in outputs { shouldPlay(id) ? output.player.play() : output.player.pause() }
    }

    /// Matches the windows to the connected monitors. Unchanged videos keep playing.
    func apply() {
        var wanted: [String: (screen: NSScreen, url: URL)] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, let url = videos[id] else { continue }
            guard FileManager.default.fileExists(atPath: url.path) else {
                log("missing video for \(screen.localizedName): \(url.path)")
                continue
            }
            wanted[id] = (screen, url)
        }

        for (id, output) in outputs where wanted[id]?.url != output.url {
            output.player.pause()
            output.window.close()
            outputs[id] = nil
        }
        for (id, target) in wanted {
            if let output = outputs[id] {
                output.window.setFrame(target.screen.frame, display: true)
            } else {
                outputs[id] = makeOutput(target.url, on: target.screen, playing: shouldPlay(id))
            }
        }
        log("showing \(outputs.count) window(s)")
    }

    private func makeOutput(_ url: URL, on screen: NSScreen, playing: Bool) -> Output {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false

        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        let looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))

        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.layer = layer
        view.wantsLayer = true
        window.contentView = view
        window.orderFront(nil)

        if playing { player.play() }
        return Output(url: url, window: window, player: player, looper: looper)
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
