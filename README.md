# macos-video-wallpaper

Research notes, agent specs, and starter plan for building a clean-room macOS utility/app that plays custom looping videos on **both the desktop and the lock screen**, using macOS's native Aerials pipeline for the lock screen and borderless desktop-level `AVPlayerLooper` windows for continuous desktop playback.

## Background

See the full technical investigation in [`docs/report.md`](./docs/report.md).

In short, macOS splits desktop and lock-screen video behavior:

1. **Lock screen (native macOS):** `loginwindow` + `WallpaperAgent` + `WallpaperAerialsExtension` natively animate any HEVC `.mov` registered in the user-writable Aerials catalog (`~/Library/Application Support/com.apple.wallpaper/aerials/`) and referenced in `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`. No `sudo`, no SIP changes, and no edits to `/Library/Application Support/com.apple.idleassetsd/` are needed.
2. **Desktop (app-owned):** `WallpaperAerialsExtension` ramps down and pauses on a still frame once unlocked (`default` presentation mode). Continuous desktop animation requires a lightweight app owning one borderless, click-through `NSWindow` per display at `kCGDesktopWindowLevel + 1` (`-2147483622`) running `AVQueuePlayer` + `AVPlayerLooper`.

## Repository Layout

```text
.
├── README.md          # Project overview, setup, and next experiments
├── AGENTS.md          # Shared contract & invariants for coding agents
├── CLAUDE.md          # Quick-start guide for Claude / CLI agents
└── docs/
    └── report.md      # Observed macOS 27.2.1 mechanism report, diffs, and POC plan
```

## Next Experiments to Run

- [ ] **Test per-display lock screen videos (`Displays.<UUID>.Idle`):** Back up `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`, register two custom `.mov` assets in `entries.json` (e.g. `...0010` and `...0011`), remove the top-level `AllSpacesAndDisplays.Idle` override, point each display's `Displays.<UUID>.Idle` entry to its own `assetID`, run `killall WallpaperAgent WallpaperAerialsExtension`, and lock the screen to verify whether macOS honors per-display lock screen videos.
- [ ] **Test `pointsOfInterest` multi-display offset behavior:** Check whether adding multiple timestamps to `pointsOfInterest` in `entries.json` causes `WallpaperAerialsExtension` to stagger start offsets across displays.
- [ ] **Build CLI/Swift POC:**
  1. Asset preparation & registration helper (silent 4K HEVC `.mov` padded to ~1 hour via track-edit segments + PNG thumbnail + `entries.json` & `Index.plist` writer).
  2. Minimal Swift/AppKit desktop playback controller (`AVQueuePlayer` + `AVPlayerLooper` at `CGWindowLevelForKey(.desktopWindow) + 1`, pausing on `com.apple.screenIsLocked`).

## Safety & Undo

- **Always back up** `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` and `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` before testing changes.
- **To undo at any time:** Open **System Settings > Wallpaper**, pick any built-in Apple wallpaper/aerial, remove any custom assets from `~/Library/Application Support/com.apple.wallpaper/aerials/`, and run:
  ```bash
  killall WallpaperAgent WallpaperAerialsExtension
  ```
