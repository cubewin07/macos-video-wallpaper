import AppKit
import AVFoundation

/// Test 2 prototype: one click-through looping video window per display. Writes no system files.
/// Usage: DesktopPlayer <video> [--seconds N]
@MainActor
final class Controller {
    private let url: URL
    private var windows: [NSWindow] = []
    private var players: [AVQueuePlayer] = []
    private var loopers: [AVPlayerLooper] = []
    /// Playback resumes only when every reason has cleared (e.g. unlock while displays still sleep).
    private var pauseReasons: Set<String> = []

    init(url: URL) { self.url = url }

    func rebuild() {
        players.forEach { $0.pause() }
        windows.forEach { $0.close() }
        windows = []; players = []; loopers = []

        for screen in NSScreen.screens {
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
            loopers.append(AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)))

            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.layer = layer
            view.wantsLayer = true
            window.contentView = view
            window.orderFront(nil)

            if pauseReasons.isEmpty { player.play() }
            windows.append(window)
            players.append(player)
        }
        log("showing \(windows.count) window(s)")
    }

    func set(_ reason: String, paused: Bool) {
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        players.forEach { pauseReasons.isEmpty ? $0.play() : $0.pause() }
        log("\(reason) \(paused ? "began" : "ended"); playing=\(pauseReasons.isEmpty)")
    }

    func status() {
        let times = players.map { String(format: "%.1f(rate %.0f)", $0.currentTime().seconds, $0.rate) }
        log("position \(times.joined(separator: " ")) loops=\(loopers.map(\.loopCount))")
    }

    func log(_ message: String) {
        print("\(Date().ISO8601Format()) \(message)")
        fflush(stdout)
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let path = arguments.first, FileManager.default.fileExists(atPath: path) else {
    print("usage: DesktopPlayer <video> [--seconds N]")
    exit(64)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller(url: URL(fileURLWithPath: path))

@MainActor
func observe(_ center: NotificationCenter, _ name: String, _ reason: String, paused: Bool) {
    center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in
        MainActor.assumeIsolated { controller.set(reason, paused: paused) }
    }
}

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
) { _ in MainActor.assumeIsolated { controller.rebuild() } }

controller.rebuild()
Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
    MainActor.assumeIsolated { controller.status() }
}
if let i = arguments.firstIndex(of: "--seconds"), i + 1 < arguments.count, let n = Double(arguments[i + 1]) {
    Timer.scheduledTimer(withTimeInterval: n, repeats: false) { _ in exit(0) }
}
app.run()
