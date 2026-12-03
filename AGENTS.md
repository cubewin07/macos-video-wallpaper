# AGENTS.md — macos-video-wallpaper

Instructions for every agent working in this repository. Start by reading [`docs/report.md`](./docs/report.md) for the observed macOS behavior and file formats.

---

## 1. Goal & Scope

Build and test a **clean-room** macOS tool/app (Swift 6, AppKit + AVFoundation, SwiftUI for the main window; `ffmpeg` is used for conversion for now) that plays custom looping videos continuously on the desktop and natively on the macOS lock screen.

- **Target OS:** macOS 14.6+ (investigation verified on macOS 27.2.1 / Build 26B131).
- **Clean-room rule:** Never copy, decompile, or redistribute third-party app binaries, licensing code, or bundled assets. Use only macOS public APIs (`AppKit`, `AVFoundation`, `CoreGraphics`) and the observed user-space macOS `com.apple.wallpaper` data formats documented in [`docs/report.md`](./docs/report.md).

---

## 2. Target Architecture

```text
Lock screen video                          Desktop video
  vwall add or the app                       Player (the menu bar app)
  • ffmpeg: silent 4K HEVC Main 10 hvc1,     • One borderless NSWindow per NSScreen
    60 fps, full range, ~8 Mbps                at (kCGDesktopWindowLevel + 1)
  • Edit-list entry repeated to ~3600 s      • ignoresMouseEvents, canJoinAllSpaces
  • Registered under "My Videos" in          • AVQueuePlayer + AVPlayerLooper
    aerials/{videos,thumbnails,manifest}     • Pauses on lock, screen saver, sleep
  The app sets it per monitor (all Spaces)    • Plays the user's file as is
  in Index.plist; unused copies are deleted
  macOS plays it
```

The two paths are independent. The app writes only the chosen monitor's `Desktop` choices in `Index.plist` (`LockScreenEdit`). Details: [`docs/report.md`](./docs/report.md) sections 6 and 7, and "Choosing the lock screen from the app".

---

## 3. Non-Negotiable Invariants

1. **User-space only — no `sudo`, no SIP changes:** Never modify `/Library/Application Support/com.apple.idleassetsd/` or `/System/`. Everything lives under `~/Library/Application Support/com.apple.wallpaper/` and app support directories.
2. **Non-sandboxed target:** App Sandbox blocks writes to `~/Library/Application Support/com.apple.wallpaper/`. Keep the app unsandboxed (or explicitly document user-granted folder access if exploring sandboxed variants).
3. **Backup before mutating system stores:** Before any test or code modifies `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` or `entries.json`, create a timestamped backup first.
4. **Preserve Apple's catalog entries:** When editing `entries.json`, parse and upsert only custom category/asset UUIDs; never strip Apple's entries or overwrite `TVIdleScreenStrings.bundle` unnecessarily.
5. **Write `Index.plist` only through `LockScreenEdit`** (decided 2026-12-04): it changes a monitor's `Desktop` choice on that monitor's own Spaces, its general choice and `SystemDefault`, keeps everything else, and refuses while "Show on all Spaces" is on. Back up first, then restart `WallpaperAgent`. **Binary plist encoding for `Configuration`:** In `Index.plist`, `Choices[0].Configuration` (and `EncodedOptionValues`) must be encoded as **binary plist `Data`** (`PropertyListSerialization.data(fromPropertyList:format:.binary)`), not raw XML strings.
6. **Power & decode hygiene:** Pause desktop `AVQueuePlayer` playback when the screen locks (`com.apple.screenIsLocked`) or sleeps (`NSWorkspace.screensDidSleepNotification`), and resume on unlock/wake. Set `preventsDisplaySleepDuringVideoPlayback = false` and `isMuted = true`.
7. **Observed vs. inferred discipline:** Clearly distinguish verified behavior from untested hypotheses in docs and commit messages (for example, catalog survival across a macOS update is currently **untested**).

---

## 4. Commands & Verification

### Inspecting macOS Wallpaper State
```bash
# Decode Index.plist (note Configuration blobs are nested binary plists)
plutil -p ~/Library/Application\ Support/com.apple.wallpaper/Store/Index.plist

# Stream live wallpaper & aerial extension logs (excluding noisy CoreMedia stats)
/usr/bin/log stream --predicate '(subsystem == "com.apple.wallpaper") AND subsystem != "com.apple.coremedia" AND subsystem != "com.apple.xpc"' --style compact

# Reload WallpaperAgent after editing Index.plist or entries.json
killall WallpaperAgent WallpaperAerialsExtension
```

### SwiftPM / Builds
If SwiftPM hits disk I/O errors in-tree on this filesystem, pass an explicit scratch path in `/tmp`:
```bash
swift build --scratch-path /tmp/macos-video-wallpaper-build
swift test  --scratch-path /tmp/macos-video-wallpaper-build
```

Do not claim a test or live lock-screen check passed unless you ran it and observed the output.

---

## 5. Next Testing Priorities

1. Restart and monitor reconnect: do registered videos and selections persist?
2. Desktop player with a different video per monitor: does the lock screen still show only the Settings choice? Confirmed with one video.
3. Real footage, including HDR and vertical video, through `vwall add`.
4. Space switches and full screen with the desktop player; display sleep.
