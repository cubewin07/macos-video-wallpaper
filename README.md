# macos-video-wallpaper

Research notes and early tools for building a clean-room macOS utility/app that plays custom looping videos on **both the desktop and the lock screen**, using macOS's native Aerials pipeline for the lock screen and borderless desktop-level `AVPlayerLooper` windows for continuous desktop playback.

## Background

See the full technical investigation in [`docs/report.md`](./docs/report.md).

In short, macOS splits desktop and lock-screen video behavior:

1. **Lock screen (native macOS):** `loginwindow` + `WallpaperAgent` + `WallpaperAerialsExtension` natively animate any HEVC `.mov` registered in the user-writable Aerials catalog (`~/Library/Application Support/com.apple.wallpaper/aerials/`) and chosen in System Settings > Wallpaper. No `sudo`, no SIP changes, and no edits to `/Library/Application Support/com.apple.idleassetsd/` are needed.
2. **Desktop (app-owned):** `WallpaperAerialsExtension` ramps down and pauses on a still frame once unlocked (`default` presentation mode). Continuous desktop animation requires a lightweight app owning one borderless, click-through `NSWindow` per display at `kCGDesktopWindowLevel + 1` (`-2147483622`) running `AVQueuePlayer` + `AVPlayerLooper`.

## Usage

Needs Swift 6 and `ffmpeg`.

```bash
swift build
.build/debug/vwall add <video> [--name <name>]   # then choose it under "My Videos" in System Settings > Wallpaper
.build/debug/vwall list
.build/debug/vwall remove <name or id>
.build/debug/DesktopPlayer <video>               # plays on the desktop until Control-C
```

Tested only on macOS 27.2.1. `vwall` crops to 16:9, drops audio, and has not been tested with HDR.

## Repository Layout

```text
.
├── Sources/vwall/          # Register videos for the lock screen
├── Sources/DesktopPlayer/  # Desktop video prototype
├── scripts/                # Test helpers
└── docs/                   # Investigation, test results, design, roadmap
```

## Next Steps

See section 7 of [`docs/report.md`](./docs/report.md).

## Safety & Undo

- **Always back up** `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` and `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` before testing changes.
- **To undo at any time:** Open **System Settings > Wallpaper**, pick any built-in Apple wallpaper/aerial, remove any custom assets from `~/Library/Application Support/com.apple.wallpaper/aerials/`, and run:
  ```bash
  killall WallpaperAgent WallpaperAerialsExtension
  ```
