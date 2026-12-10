import Foundation
import Testing
@testable import WallpaperCore

@Suite struct LockScreenRefreshTests {
    @Test func accumulatesLockedPlaybackAcrossCyclesAndResetsOnUnlock() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var refresh = LockScreenRefresh(now: t0, playbackLimit: 45 * 60, maxAge: 24 * 60 * 60)

        // Lock for 20 minutes -> unlock: not yet at limit
        let r1 = refresh.setLocked(true, at: t0)
        #expect(!r1)
        let r2 = refresh.setLocked(false, at: t0.addingTimeInterval(20 * 60))
        #expect(!r2)
        #expect(refresh.accumulatedPlayback == 20 * 60)

        // Lock for another 26 minutes -> hits 46m >= 45m, resets on unlock
        let r3 = refresh.setLocked(true, at: t0.addingTimeInterval(30 * 60))
        #expect(!r3)
        #expect(!refresh.shouldReset(at: t0.addingTimeInterval(56 * 60))) // never while still locked
        let r4 = refresh.setLocked(false, at: t0.addingTimeInterval(56 * 60))
        #expect(r4)
        #expect(refresh.accumulatedPlayback == 46 * 60)

        refresh.didReset(at: t0.addingTimeInterval(56 * 60))
        #expect(refresh.accumulatedPlayback == 0)
        #expect(!refresh.shouldReset(at: t0.addingTimeInterval(56 * 60)))
    }

    @Test func doesNotCountDisplayOrSystemSleepTowardPlayback() {
        let t0 = Date(timeIntervalSince1970: 2_000_000)
        var refresh = LockScreenRefresh(now: t0, playbackLimit: 45 * 60, maxAge: 24 * 60 * 60)

        // Lock -> 10m awake -> display sleeps 2 hours -> wakes for 5m -> unlocks
        #expect(refresh.setLocked(true, at: t0) == false)
        _ = refresh.setDisplayAsleep(true, at: t0.addingTimeInterval(10 * 60))
        #expect(!refresh.isPlayingLockScreen)
        _ = refresh.setDisplayAsleep(false, at: t0.addingTimeInterval(130 * 60))
        #expect(refresh.isPlayingLockScreen)
        let unlockAfterDisplaySleep = refresh.setLocked(false, at: t0.addingTimeInterval(135 * 60))
        #expect(!unlockAfterDisplaySleep)

        // Only the 15 minutes while awake count
        #expect(refresh.accumulatedPlayback == 15 * 60)

        // Same for system sleep
        _ = refresh.setLocked(true, at: t0.addingTimeInterval(140 * 60))
        _ = refresh.setSystemAsleep(true, at: t0.addingTimeInterval(145 * 60))
        _ = refresh.setSystemAsleep(false, at: t0.addingTimeInterval(205 * 60))
        let unlockAfterSystemSleep = refresh.setLocked(false, at: t0.addingTimeInterval(205 * 60))
        #expect(!unlockAfterSystemSleep)
        #expect(refresh.accumulatedPlayback == 20 * 60)
    }

    @Test func waitsUntilBothLockAndScreenSaverEndBeforeResetting() {
        let t0 = Date(timeIntervalSince1970: 3_000_000)
        var refresh = LockScreenRefresh(now: t0, playbackLimit: 30 * 60, maxAge: 24 * 60 * 60)

        _ = refresh.setScreenSaverActive(true, at: t0)
        _ = refresh.setLocked(true, at: t0.addingTimeInterval(5 * 60))
        // Screen saver stops after 35m, but screen is still locked -> must NOT reset yet
        let afterSaver = refresh.setScreenSaverActive(false, at: t0.addingTimeInterval(35 * 60))
        #expect(!afterSaver)
        // Unlocking now triggers the reset
        let afterUnlock = refresh.setLocked(false, at: t0.addingTimeInterval(36 * 60))
        #expect(afterUnlock)
        #expect(refresh.accumulatedPlayback == 36 * 60)
    }

    @Test func resetsOnUnlockAfterMaxAgeEvenWithBriefLocks() {
        let t0 = Date(timeIntervalSince1970: 4_000_000)
        var refresh = LockScreenRefresh(now: t0, playbackLimit: 45 * 60, maxAge: 24 * 60 * 60)

        let nextDay = t0.addingTimeInterval(24 * 60 * 60 + 60)
        let onLock = refresh.setLocked(true, at: nextDay)
        #expect(!onLock)
        let onUnlock = refresh.setLocked(false, at: nextDay.addingTimeInterval(15))
        #expect(onUnlock)

        refresh.didReset(at: nextDay.addingTimeInterval(15))
        #expect(!refresh.shouldReset(at: nextDay.addingTimeInterval(30)))
    }

    @Test func ignoresBackwardsClockJump() {
        let t0 = Date(timeIntervalSince1970: 5_000_000)
        var refresh = LockScreenRefresh(now: t0, playbackLimit: 45 * 60, maxAge: 24 * 60 * 60)

        _ = refresh.setLocked(true, at: t0)
        let onUnlock = refresh.setLocked(false, at: t0.addingTimeInterval(-300))
        #expect(!onUnlock)
        #expect(refresh.accumulatedPlayback == 0)
    }
}
