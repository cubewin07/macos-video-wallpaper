import AppKit
import WallpaperCore

/// Watches lock, screen saver, and sleep/wake events and silently restarts `WallpaperAgent` +
/// `WallpaperAerialsExtension` on unlock once playback nears the 1-hour edit-list limit (#37).
@MainActor
final class LockScreenRefresher {
    private var state = LockScreenRefresh()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var isRestarting = false

    /// Called when a reset is due and safe; runs `killall WallpaperAgent WallpaperAerialsExtension`.
    var onReset: ((_ reason: String) -> Void)?
    /// Returns false when no custom lock screen videos exist or a lock-screen edit is in flight.
    var canReset: () -> Bool = { true }

    func start() {
        guard observers.isEmpty else { return }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, "com.apple.screenIsLocked") { $0.setLocked(true, at: $1) }
        observe(distributed, "com.apple.screenIsUnlocked") { $0.setLocked(false, at: $1) }
        observe(distributed, "com.apple.screensaver.didstart") { $0.setScreenSaverActive(true, at: $1) }
        observe(distributed, "com.apple.screensaver.didstop") { $0.setScreenSaverActive(false, at: $1) }

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.setDisplayAsleep(true, at: $1) }
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.setDisplayAsleep(false, at: $1) }
        observe(workspace, NSWorkspace.willSleepNotification.rawValue) { $0.setSystemAsleep(true, at: $1) }
        observe(workspace, NSWorkspace.didWakeNotification.rawValue) { $0.setSystemAsleep(false, at: $1) }
    }

    func stop() {
        for (center, token) in observers {
            center.removeObserver(token)
        }
        observers = []
    }

    /// Called when another flow (such as choosing a lock screen video) already restarted the daemon.
    func noteExternalReset(at now: Date = Date()) {
        state.didReset(at: now)
    }

    private func observe(_ center: NotificationCenter, _ name: String,
                         update: @escaping @MainActor (inout LockScreenRefresh, Date) -> Bool) {
        let token = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = Date()
                let shouldReset = update(&self.state, now)
                guard shouldReset, !self.isRestarting, self.canReset() else { return }
                let playedMinutes = Int((self.state.accumulatedPlayback / 60).rounded())
                let reason = self.state.accumulatedPlayback >= self.state.playbackLimit
                    ? "after \(playedMinutes)m of lock-screen playback"
                    : "after 24h uptime"
                self.isRestarting = true
                self.state.didReset(at: now)
                self.onReset?(reason)
                self.isRestarting = false
            }
        }
        observers.append((center, token))
    }
}
