# CLAUDE.md — macos-video-wallpaper

Clean-room macOS custom video wallpaper & animated lock-screen project (Swift 6, AppKit + AVFoundation). Read [`AGENTS.md`](./AGENTS.md) for the full agent contract and [`docs/report.md`](./docs/report.md) for the observed macOS internals.

## Current State

- Investigation phase complete on **macOS 27.2.1 (26B131)**; no Swift package or Xcode project exists yet.
- Next step: test per-display `Displays.<UUID>.Idle` in `Index.plist` and build the minimal POC (video registration + AppKit desktop player).

## Key macOS Paths

| Component | Path |
|---|---|
| User Aerials dir | `~/Library/Application Support/com.apple.wallpaper/aerials/` |
| Aerials manifest | `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` |
| Aerials videos / thumbs | `~/Library/Application Support/com.apple.wallpaper/aerials/{videos,thumbnails}/<UUID>.{mov,png}` |
| Wallpaper store | `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` |
| System Aerials (read-only) | `/Library/Application Support/com.apple.idleassetsd/` (do not modify) |

## Essential Commands

```bash
# Inspect Index.plist
plutil -p ~/Library/Application\ Support/com.apple.wallpaper/Store/Index.plist

# Reload wallpaper daemon after editing Index.plist or entries.json
killall WallpaperAgent WallpaperAerialsExtension

# Live wallpaper subsystem logs (without CoreMedia frame spam; note /usr/bin/log in zsh!)
/usr/bin/log stream --predicate 'subsystem == "com.apple.wallpaper" AND subsystem != "com.apple.coremedia" AND subsystem != "com.apple.xpc"' --style compact

# SwiftPM builds (use /tmp scratch path if in-tree .build hits disk I/O errors)
swift build --scratch-path /tmp/macos-video-wallpaper-build
```

## Invariants & Gotchas

- **Unsandboxed, no `sudo`:** Never touch `/Library/Application Support/com.apple.idleassetsd/`. Always back up `Index.plist` and `entries.json` before editing.
- **`zsh` builtin trap:** `log` is a `zsh` builtin; always invoke `/usr/bin/log`.
- **Silent HEVC + 1-hour duration:** Lock-screen `.mov` files should be silent (`0` audio tracks) HEVC (`hvc1`). Repeat track segments via `AVMutableComposition` to ~3600 s so long lock sessions don't stop without duplicating video frames.
- **Nested binary plist:** `Choices[0].Configuration` inside `Index.plist` is a binary plist `Data` blob (`{"assetID": "<UUID>"}`), not a plain dictionary.
- **Desktop window level:** Place desktop `AVPlayerLayer` windows at `Int(CGWindowLevelForKey(.desktopWindow)) + 1` (`-2147483622`), with `ignoresMouseEvents = true`, and pause players on `com.apple.screenIsLocked`.
- **Remote manifest refreshes:** `WallpaperAerialsExtension` periodically refreshes `entries.json` (`com.apple.wallpaper.aerial.plist`); re-verify/re-upsert custom entries on app launch.
