import AppKit
import WallpaperCore

/// Watches lock, screen saver, and sleep/wake events and silently restarts `WallpaperAgent` +
/// `WallpaperAerialsExtension` on unlock once playback nears the 1-hour edit-list limit (#37).
@MainActor
final class LockScreenRefresher {
    private var state = LockScreenRefresh()
    nonisolated(unsafe) private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var isRestarting = false

    /// Called when a reset is due and safe; returns true if the daemons were actually restarted.
    var onReset: (@MainActor (_ reason: String) async -> Bool)?
    /// Returns false while a lock-screen edit or app shutdown is in flight.
    var canReset: () -> Bool = { true }

    deinit {
        for (center, token) in observers {
            center.removeObserver(token)
        }
    }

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
                _ = update(&self.state, now)
                guard let reason = self.state.resetReason(at: now),
                      !self.isRestarting,
                      self.canReset(),
                      let onReset = self.onReset
                else { return }
                let description = Self.describe(reason)
                self.isRestarting = true
                Task { @MainActor [weak self] in
                    defer { self?.isRestarting = false }
                    let reloaded = await onReset(description)
                    guard let self, reloaded else { return }
                    self.state.didReset(at: Date())
                }
            }
        }
        observers.append((center, token))
    }

    private static func describe(_ reason: LockScreenRefresh.ResetReason) -> String {
        switch reason {
        case .playbackLimit(let seconds):
            let minutes = max(1, Int((seconds / 60).rounded()))
            return "after \(minutes)m of lock-screen playback"
        case .maxAge(let seconds):
            let hours = max(1, Int((seconds / 3600).rounded()))
            return "after \(hours)h since last reset"
        }
    }
}
