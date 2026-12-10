import Foundation

/// Tracks how long `WallpaperAerialsExtension` has been actively playing on the lock screen
/// or screen saver, and decides when to restart it on unlock so playback resets back to 0 s
/// before hitting the 1-hour edit-list padding limit (issue #37).
public struct LockScreenRefresh: Equatable, Sendable {
    /// Active lock-screen / screen-saver playback time before resetting on the next unlock.
    /// Defaults to 45 minutes — comfortably below the 60-minute pad in `Pad.pad`.
    public let playbackLimit: TimeInterval
    /// Maximum wall-clock time since the last reset before refreshing on unlock, guarding
    /// against `WallpaperAerialsExtension` stalling after multi-day uptime.
    public let maxAge: TimeInterval

    public private(set) var isLocked = false
    public private(set) var isScreenSaverActive = false
    public private(set) var isDisplayAsleep = false
    public private(set) var isSystemAsleep = false
    public private(set) var accumulatedPlayback: TimeInterval = 0
    public private(set) var lastReset: Date
    private var activeSince: Date?

    public init(
        now: Date = Date(),
        playbackLimit: TimeInterval = 45 * 60,
        maxAge: TimeInterval = 24 * 60 * 60
    ) {
        self.lastReset = now
        self.playbackLimit = max(1, playbackLimit)
        self.maxAge = max(1, maxAge)
    }

    /// True while `WallpaperAerialsExtension` is actively animating (locked or screen saver, and awake).
    public var isPlayingLockScreen: Bool {
        (isLocked || isScreenSaverActive) && !isDisplayAsleep && !isSystemAsleep
    }

    /// True when the user is back on the desktop and awake — safe to restart `WallpaperAgent`
    /// without interrupting the lock screen or screen saver.
    public var isSafeToReset: Bool {
        !isLocked && !isScreenSaverActive && !isDisplayAsleep && !isSystemAsleep
    }

    @discardableResult
    public mutating func setLocked(_ locked: Bool, at now: Date) -> Bool {
        updatePlayback(at: now)
        isLocked = locked
        syncActiveStart(at: now)
        return shouldReset(at: now)
    }

    @discardableResult
    public mutating func setScreenSaverActive(_ active: Bool, at now: Date) -> Bool {
        updatePlayback(at: now)
        isScreenSaverActive = active
        syncActiveStart(at: now)
        return shouldReset(at: now)
    }

    @discardableResult
    public mutating func setDisplayAsleep(_ asleep: Bool, at now: Date) -> Bool {
        updatePlayback(at: now)
        isDisplayAsleep = asleep
        syncActiveStart(at: now)
        return shouldReset(at: now)
    }

    @discardableResult
    public mutating func setSystemAsleep(_ asleep: Bool, at now: Date) -> Bool {
        updatePlayback(at: now)
        isSystemAsleep = asleep
        syncActiveStart(at: now)
        return shouldReset(at: now)
    }

    /// True when we are back on the awake desktop and either accumulated lock-screen playback
    /// reached `playbackLimit` or `WallpaperAerialsExtension` has gone `maxAge` without a reset.
    public func shouldReset(at now: Date) -> Bool {
        guard isSafeToReset else { return false }
        if accumulatedPlayback >= playbackLimit { return true }
        if now.timeIntervalSince(lastReset) >= maxAge { return true }
        return false
    }

    /// Records that `WallpaperAgent` and `WallpaperAerialsExtension` were restarted.
    public mutating func didReset(at now: Date) {
        accumulatedPlayback = 0
        lastReset = now
        activeSince = isPlayingLockScreen ? now : nil
    }

    private mutating func updatePlayback(at now: Date) {
        guard let start = activeSince else { return }
        let elapsed = now.timeIntervalSince(start)
        if elapsed > 0 {
            accumulatedPlayback += elapsed
        }
        activeSince = nil
    }

    private mutating func syncActiveStart(at now: Date) {
        activeSince = isPlayingLockScreen ? now : nil
    }
}
