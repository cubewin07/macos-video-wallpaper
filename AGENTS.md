# AGENTS.md — macos-video-wallpaper

Instructions for every agent working in this repository. Start by reading [`docs/report.md`](./docs/report.md) for the observed macOS behavior and file formats.

---

## 1. Goal & Scope

Build and test a **clean-room** macOS tool/app (Swift 6, AppKit + AVFoundation) that plays custom looping videos continuously on the desktop and natively on the macOS lock screen.

- **Target OS:** macOS 14.6+ (investigation verified on macOS 27.2.1 / Build 26B131).
- **Clean-room rule:** Never copy, decompile, or redistribute third-party app binaries, licensing code, or bundled assets. Use only macOS public APIs (`AppKit`, `AVFoundation`, `CoreGraphics`) and the observed user-space macOS `com.apple.wallpaper` data formats documented in [`docs/report.md`](./docs/report.md).

---

## 2. Target Architecture

```text
Custom Source Video (.mp4 / .mov)
   │
   ├──► Desktop Stream (App-owned)
   │      • Downscaled 1080p HEVC/H.264 loop
   │      • One borderless NSWindow per NSScreen at (kCGDesktopWindowLevel + 1)
   │      • ignoresMouseEvents = true, collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
   │      • AVQueuePlayer + AVPlayerLooper; pause on com.apple.screenIsLocked
   │
   └──► Lock Screen Asset (macOS-owned)
          • Silent 4K HEVC (.mov, hvc1, 0 audio tracks)
          • Track edit-list segments repeated to ~3600s (AVMutableComposition / passthrough)
          • Staged in ~/Library/Application Support/com.apple.wallpaper/aerials/{videos,thumbnails}/
          • Upserted in ~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json
          • Referenced in ~/Library/Application Support/com.apple.wallpaper/Store/Index.plist
            (Provider: "com.apple.wallpaper.choice.aerials", Configuration: binary plist {"assetID": "<UUID>"})
          • Reloaded via `killall WallpaperAgent WallpaperAerialsExtension`
```

---

## 3. Non-Negotiable Invariants

1. **User-space only — no `sudo`, no SIP changes:** Never modify `/Library/Application Support/com.apple.idleassetsd/` or `/System/`. Everything lives under `~/Library/Application Support/com.apple.wallpaper/` and app support directories.
2. **Non-sandboxed target:** App Sandbox blocks writes to `~/Library/Application Support/com.apple.wallpaper/`. Keep the app unsandboxed (or explicitly document user-granted folder access if exploring sandboxed variants).
3. **Backup before mutating system stores:** Before any test or code modifies `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` or `entries.json`, create a timestamped backup first.
4. **Preserve Apple's catalog entries:** When editing `entries.json`, parse and upsert only custom category/asset UUIDs; never strip Apple's entries or overwrite `TVIdleScreenStrings.bundle` unnecessarily.
5. **Binary plist encoding for `Configuration`:** In `Index.plist`, `Choices[0].Configuration` (and `EncodedOptionValues`) must be encoded as **binary plist `Data`** (`PropertyListSerialization.data(fromPropertyList:format:.binary)`), not raw XML strings.
6. **Power & decode hygiene:** Pause desktop `AVQueuePlayer` playback when the screen locks (`com.apple.screenIsLocked`) or sleeps (`NSWorkspace.screensDidSleepNotification`), and resume on unlock/wake. Set `preventsDisplaySleepDuringVideoPlayback = false` and `isMuted = true`.
7. **Observed vs. inferred discipline:** Clearly distinguish verified behavior from untested hypotheses in docs and commit messages (for example, per-display `Displays.<UUID>.Idle` lock screen behavior is currently **untested**).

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

### SwiftPM / Builds (when Swift code is added)
If SwiftPM hits disk I/O errors in-tree on this filesystem, pass an explicit scratch path in `/tmp`:
```bash
swift build --scratch-path /tmp/macos-video-wallpaper-build
swift test  --scratch-path /tmp/macos-video-wallpaper-build
```

Do not claim a test or live lock-screen check passed unless you ran it and observed the output.

---

## 5. Next Testing Priorities

1. **Verify per-display lock screen support:** Test removing `AllSpacesAndDisplays` (`Idle`) from `Index.plist` and assigning two different custom `assetID`s (`...0010` and `...0011`) to `Displays.<Display1_UUID>.Idle` and `Displays.<Display2_UUID>.Idle` (+ matching `Spaces.*.Displays.*.Idle` keys), then locking the screen while watching `log stream` for `WallpaperAgent` and `WallpaperAerialsExtension`.
2. **Verify `pointsOfInterest` behavior:** Test whether adding multiple timestamp keys to `pointsOfInterest` in `entries.json` staggers playback offsets across two monitors.
3. **Implement minimal POC:** Build a small script/Swift CLI to register a custom looping video + an AppKit desktop player prototype.
