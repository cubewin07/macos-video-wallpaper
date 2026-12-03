# macos-video-wallpaper

A small clean-room macOS menu bar app that plays your own looping videos on **both the desktop and the lock screen**: the desktop through its own windows, the lock screen through macOS's native Aerials pipeline.

## Background

See the full technical investigation in [`docs/report.md`](./docs/report.md).

In short, macOS splits desktop and lock-screen video behavior:

1. **Lock screen (native macOS):** `loginwindow` + `WallpaperAgent` + `WallpaperAerialsExtension` natively animate any HEVC `.mov` registered in the user-writable Aerials catalog (`~/Library/Application Support/com.apple.wallpaper/aerials/`) and chosen in System Settings > Wallpaper. No `sudo`, no SIP changes, and no edits to `/Library/Application Support/com.apple.idleassetsd/` are needed.
2. **Desktop (app-owned):** `WallpaperAerialsExtension` ramps down and pauses on a still frame once unlocked (`default` presentation mode). Continuous desktop animation requires a lightweight app owning one borderless, click-through `NSWindow` per display at `kCGDesktopWindowLevel + 1` (`-2147483622`) running `AVQueuePlayer` + `AVPlayerLooper`.

## Usage

Needs Swift 6 and `ffmpeg` (`brew install ffmpeg`).

```bash
scripts/make-app.sh
```

```bash
open "dist/Video Wallpaper.app"
```

To open it from Spotlight or Launchpad, copy it to Applications first:

```bash
ditto "dist/Video Wallpaper.app" "/Applications/Video Wallpaper.app"
```

The app lives in the menu bar. Click its icon for quick controls: change or pause the video on each monitor, pause everything, see lock screen videos, start at login, show in Dock, and open the data folder. Right-click it for Open Gallery and Quit.

"Open Gallery…" opens the main window, which shows your monitors above your videos:

- **My Videos:** add MP4 or MOV files. The app remembers where they are; it does not copy or delete them.
- **Desktop:** select a monitor and a video, then "Set on …" (or double-click the video). It plays while the app runs.
- **Lock screen:** open a video's "Lock Screen" menu and tick a monitor (or "All Monitors"). The first time, a copy is converted for macOS (needs `ffmpeg`); the app then sets it on every Space of that monitor. While it works, the video's card shows a ring with the percentage and the step, then a check when it is on the lock screen; the bottom bar (and the menu bar popover) shows the steps (Check, Convert, Loop, Add, Set) as a tracker, with the current one in words. Converting is the long step: its part of the track fills as it goes, and both places say about how long is left. macOS plays it, with or without the app. A lock badge on the card shows which monitors use it. "Show on all Spaces" in System Settings must be off.
- **Lock Screen view:** the Desktop / Lock Screen switch next to the "Monitors" title shows each monitor as its lock screen looks, with the clock and the account over the video (Apple wallpapers show only their name). Select a video and click "Preview" to try it on the selected monitor's lock screen, then "Set on Lock Screen" to use it. A preview of a video not yet converted is close but not exact, as the lock screen first crops it to 16:9.
- **Spanned:** the Separate / Spanned switch (gallery and menu bar popover) spreads one video across monitors as they are arranged in System Settings, cropped to fill them; it is one player, so the monitors stay in step. It starts on the monitors the video fits best. Each monitor's Span button adds it to the panorama or takes it out, so with two monitors one can show the wide video and the other its own. A line under the monitors says how many monitors wide the video is and how much is cut off, and offers a better set of monitors. Setting a video on a spanned monitor takes only that monitor out; Separate brings back each monitor's earlier video.
- **New Scene (studio):** pick a clip, set Start and End, click the preview to choose what stays in view when a monitor crops it, and keep "Seamless loop" on so the end blends into the start. The scene is made no taller than your tallest monitor, as silent HEVC, and can also get a lock screen version, so showing it on a lock screen later needs no conversion. Scenes made here are kept in the data folder under `scenes/`; removing one from My Videos moves it to the Trash. Needs `ffmpeg` (`brew install ffmpeg`).
- **Scenes:** "Add Videos…" also takes `.wallpaperscene` folders: a video with a loop range and a focus point to keep in view when the monitor crops it, made with `vwall scene new`. See [docs/scene-format.md](./docs/scene-format.md).
- **Where each video shows:** the line under each video's name says "On Right", "Spanned: Left + Right", "Lock screen" or "Not in use"; hover it for the full monitor names.
- **Saving power:** desktop videos pause on battery power, while macOS reports the Mac is hot, and on a monitor hidden behind a full-screen app, keeping the last frame on screen. Each can be turned off in the menu bar popover or the gallery's gear. Finding hidden monitors reads window positions only, so no Screen Recording permission is needed.
- **Evening lighting:** off by default; turn it on in the "Evening" section of the menu bar popover (or the gallery's gear). Desktop videos warm up from the evening start (19:00), dim over the hour before bedtime (23:00), and stay warm and dim until you wake (07:00), then fade back over 30 minutes. Between bedtime and waking, scenes that have a `night` variant play it. The section lists each time with what happens then, marks the current one "Now", and opens a half-hour menu when you click a time. Gentle, Medium, Strong or Custom (two sliders) sets how warm and dark it gets; "Preview the bedtime look" shows it on the desktop until you turn it off or close the panel. Videos keep playing when the look turns on or off. By day nothing is drawn differently, so it costs nothing; while the grade is on, videos draw through Metal (about 6 points more CPU, [docs/render-pipeline.md](./docs/render-pipeline.md)).
- **Settings (gear):** start at login. Move the app to its permanent folder (such as `/Applications`) before turning this on.

Where files go:

- Desktop videos play from where they are; the app only remembers the path in `~/Library/Application Support/macos-video-wallpaper/settings.json`.
- A lock screen video is a converted copy in `~/Library/Application Support/com.apple.wallpaper/aerials/videos/`, plus a backup copy (used to restore it; on APFS it takes no extra space) in `~/Library/Application Support/macos-video-wallpaper/library/`. Only videos a lock screen uses keep a copy: when no monitor, Space or disconnected monitor uses one any more, the app deletes both, and converts again if you pick it later. Copies with no file in My Videos (added with `vwall`) are kept. Your original file is never changed.
- Before each lock screen change the app saves `Index.plist` and `entries.json` under `~/Library/Application Support/macos-video-wallpaper/backups/`.

Lock screen videos can also be managed from the command line:

```bash
swift build
.build/debug/vwall add <video> [--name <name>]
.build/debug/vwall list
.build/debug/vwall remove <name or id>
.build/debug/vwall restore   # also done each time the app starts
.build/debug/vwall lock <name or id> all | <display UUID>...   # set it as those monitors' lock screen
.build/debug/vwall scene new <video> [--loop 2-30] [--focus 0.3,0.5] [--copy]
.build/debug/vwall scene make <video> [--trim 4-24] [--crossfade 1] [--height 1440] [--focus 0.3,0.5] [--lock]
.build/debug/vwall scene check <folder.wallpaperscene>
```

Tested only on macOS 27. Lock screen videos are cropped to 16:9, lose their audio and have not been tested with HDR.

## Repository Layout

```text
.
├── Sources/WallpaperCore/  # Lock screen catalog, conversion, saved settings, scene format
├── Sources/VideoWallpaper/ # Menu bar app and desktop player
├── Sources/vwall/          # Command line for lock screen videos and scenes
├── Sources/RenderBench/    # Development tool comparing render pipelines (docs/render-pipeline.md)
├── Tests/                  # swift test (uses a throwaway catalog)
├── packaging/              # Info.plist for the app bundle
├── scripts/                # App build and test helpers
└── docs/                   # Investigation, test results, design, roadmap
```

Set `VWALL_ROOT` to a copy of the aerials folder to try the app or `vwall` without touching the real catalog or settings.

## Next Steps

The rest of the [feature roadmap](./docs/feature-roadmap.md).

## Safety & Undo

- **Always back up** `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` and `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` before testing changes.
- **To undo at any time:** Open **System Settings > Wallpaper**, pick any built-in Apple wallpaper/aerial, remove any custom assets from `~/Library/Application Support/com.apple.wallpaper/aerials/`, and run:
  ```bash
  killall WallpaperAgent WallpaperAerialsExtension
  ```
