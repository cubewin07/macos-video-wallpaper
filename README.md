<div align="center">

<img src="docs/images/app-icon.png" width="128" alt="Video Wallpaper icon">

# Video Wallpaper

**Your own looping videos on the macOS desktop *and* the lock screen.**

A small menu bar app. No `sudo`, no SIP changes, nothing touched outside your home folder.

![macOS 27](https://img.shields.io/badge/macOS-27-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![No sudo](https://img.shields.io/badge/sudo-not%20needed-2ea44f)
![Menu bar app](https://img.shields.io/badge/lives%20in-the%20menu%20bar-8B5CF6)

[Features](#features) · [Get started](#get-started) · [How it works](#how-it-works) · [Command line](#command-line) · [Safety & undo](#safety--undo)

</div>

---

## Features

| | |
|---|---|
| 🖥️ **A video on each monitor** | Pick a different video for every monitor, or pause one. It plays while the app runs. |
| 🔒 **Lock screen videos** | Plays on the lock screen through macOS's own Aerials player, with or without the app running. The app converts the video the first time and sets it per monitor. |
| 🌄 **Span across monitors** | Spread one wide video across your monitors as they are arranged. One player drives them all, so they stay in step. |
| 🎬 **Scene studio** | Trim a clip, choose what stays in view when a monitor crops it, and blend the end into the start for a loop with no jump. |
| 🌙 **Evening lighting** | Videos warm up in the evening, dim before bedtime and fade back in the morning. Scenes can switch to a night version. |
| 🌅 **Day scenes** | A scene with dawn, day, dusk, night or rain versions plays the one that fits the sky outside, and fades between them. |
| 🪟 **React to windows** | Frames the active window with a blurred cinema backdrop + soft glow (or frosted halo) and reveals uncovered desktop regions. Off on battery or heat. |
| 💧 **Interactive desktop** | Click bare desktop for ripples, bloom or sparks, or keep a companion there (**fox, koi, jellyfish, butterflies or sky dragon**) that you can drag and throw, that stands on your windows and roams between monitors. Add **toys** (ball, yarn, balloon) and **weather** (snow, rain, leaves, wind) that behave like the real thing. Off on battery or heat. |
| 🔋 **Saves power** | Pauses on battery, when the Mac runs hot, and on a monitor hidden behind a full-screen app. No Screen Recording permission needed. |
| 🚦 **Edge glow** | A thin line along the screen edges, above all windows, shows when a coding agent works (blue), needs you (amber) or something failed (red). Needs Pulse, a local event bus that is not public yet. |
| ⛈️ **Dev weather** | A failed test, build or CI run brings a storm to the desktop, passing clears the sky, and leaves drift while a coding agent works. Also needs Pulse. |
| 🏁 **Daily recap** | Once a day, when you finish work, a card shows your commits, focus time, tests and busiest projects. Also needs Pulse, version 0.4 or later. |
| ⌨️ **`vwall` command line** | Add, list, remove and set lock screen videos, and make scenes, from a script. |

## Get started

You need **Swift 6** and **ffmpeg** (`brew install ffmpeg`).

```bash
scripts/make-app.sh                                               # builds dist/Video Wallpaper.app
open "dist/Video Wallpaper.app"
ditto "dist/Video Wallpaper.app" "/Applications/Video Wallpaper.app"   # optional: for Spotlight and Launchpad
```

Then:

1. **Click the sun icon** in the menu bar for quick controls: change or pause each monitor's video, pause everything, and tiles (**Companion**, **Evening lighting**, **Window focus**, **Lock screen**, **Toys**, **Weather**, **Edge glow**, **Day scenes**, **Daily recap**), each with its own page. The gear holds the app settings. Right-click the icon to pause, play the daily recap, open the gallery or quit.
2. **Open Gallery…** and drop MP4 or MOV files in, or click **Add Videos…**. The app remembers where they are and never copies or changes them.
3. **Desktop:** drag a video onto a monitor. Or select it and click *Set* beside a monitor on the right, or double-click it for the selected monitor.
4. **Lock screen:** click *Set* under *Lock screen* on the right, or pick a video on the popover's *Lock screen* page.

> [!NOTE]
> Turn off *Show on all Spaces* in System Settings › Wallpaper. The app sets a lock screen on every Space of a monitor itself.

<details>
<summary><b>The gallery in detail</b></summary>

<br>

- **My Videos:** your MP4 and MOV files, and `.wallpaperscene` folders. The line under each name says where it plays ("On Right", "Spanned: Left + Right"), or its picture size; hover it for full monitor names. The column on the right lists every place the selected video can go, and its **⋯** menu makes a scene, shows the file in Finder or removes it. If a file was moved, *Find File…* points every monitor at its new place.
- **Keyboard:** arrow keys move between videos, Return puts one on the selected monitor and Delete removes it. ⌘O adds videos, ⌘N makes a scene, ⌘P pauses all monitors and ⌘, opens the settings.
- **Lock screen progress:** while a video is converted and set, its card shows a ring with the percentage, then a check. The top of the right column (and the popover's *Lock screen* page) shows the steps and roughly how long is left. A lock badge on a card names the monitors that use it, or is only a lock when all do.
- **Lock Screen view:** the *Desktop / Lock Screen* switch at the top shows each monitor as its lock screen looks, with the clock over the video. Click a video to try it on the selected monitor, then *Set on Lock Screen*. A preview of a video not yet converted is close but not exact: the lock screen first crops it to 16:9.
- **Spanned:** the *Separate / Spanned* switch spreads one video across monitors, cropped to fill them, starting on the monitors it fits best. Each monitor's *Span* button adds it or takes it out. A line under the monitors says how many monitors wide the video is, how much is cut off, and suggests a better set. Setting a video on a spanned monitor takes only that monitor out; *Separate* brings back each monitor's earlier video.
- **New Scene (studio):** pick a clip, set Start and End, click the preview to choose the focus point, and keep *Seamless loop* on. The scene is made no taller than your tallest monitor, as silent HEVC, and can also get a lock screen version so a lock screen needs no conversion later. Scenes are kept in the data folder under `scenes/`; removing one from My Videos moves it to the Trash.
- **Evening lighting:** off by default; turn it on with the *Evening lighting* tile in the popover or under *Effects* in the gallery. Videos warm up from the evening (19:00), dim over the hour before bedtime (23:00), stay warm and dim until you wake (07:00), then fade back over 30 minutes. Click a time to change it. *Gentle*, *Medium*, *Strong* or *Custom* sets how warm and dark it gets, and *Preview the bedtime look* shows it now. By day nothing is drawn differently; while the look is on, videos draw through Metal (about 6 points more CPU, see [render-pipeline.md](./docs/render-pipeline.md)).
- **Day scenes:** off by default; turn it on with the *Day scenes* tile in the popover. The sun is worked out on your Mac for the main city of your time zone, or for the latitude and longitude you enter. *Rain when it rains here* is a separate switch: it sends that position, rounded to about 10 km, to open-meteo.com every 30 minutes. Give a scene more versions with `vwall scene add`. During evening lighting's bedtime the night version stays.
- **React to windows:** off by default; turn it on with the *Window focus* tile in the popover or under *Effects* in the gallery. **Backdrop** mode blurs and dims the surrounding desktop while framing the active window with a soft glow (clicking the bare desktop brings everything back into focus); **Halo** mode keeps the outer desktop crisp and casts a wide frosted blur behind the active window. Uncovered regions subtly bloom and zoom as windows move or close. Its page switches between Backdrop/Halo, *Subtle / Balanced / Dramatic* presets, and individual sliders. Uses the Metal path while active, and turns itself off automatically on battery power or when macOS reports the Mac is hot.
- **Interactive desktop:** off by default; turn it on with the *Companion* tile in the popover, or with the switch beside one under *Companions* or *Effects* in the gallery. One companion or click effect runs at a time; clicking a card in the gallery only shows it, and double-clicking turns it on. Clicking bare desktop (not a window, menu bar, or Dock) triggers either shader **Effects** — **Ripple** (radial lens refraction + specular crest), **Bloom** (soft expanding light pulse), or **Sparks** (drifting bioluminescent particles) across single monitors or panorama bezels — or a Retina desktop **Companion**: **Spirit Fox** (chases dropped fireflies, pets with hearts, double-click backflips, wanders, and naps when idle), **Koi Pond** (three articulated koi across 9 Nishikigoi breeds swim autonomously, splash when clicked, and swarm to eat dropped treats), **Jellyfish** (bioluminescent drifters with bell-pulse propulsion and flowing tentacles that chase dropped plankton and recoil when tapped), **Butterflies** (four articulated butterflies across classic, swallowtail, and glasswing species that perch on bloomed nectar flowers and scatter shimmer), or **Sky Dragon** (16-segment celestial dragon that swoops after Spirit Pearls and surges with starlight mist). Each monitor gets its own deterministic seed and slot so companions have distinct colors, species/breeds, and independent autonomous movement patterns across displays. You can change the energy or strength, the size, and the coat or colours. Auto-offs on battery or when the Mac is hot.
- **Living with companions:** over bare desktop they notice the pointer: drag one and throw it (it bounces off your windows, and the fox tumbles and lands on its paws), or just click to pet or tap. You can try all of this in the picture beside the *Companions* shelf in the gallery. With *Windows are solid* the fox walks, jumps and naps on window tops and the Dock, butterflies perch there, and the others steer around. With *Roam between monitors* they cross where monitors touch. Each of the three has a switch. While the pointer is over a companion, a desktop icon underneath cannot be clicked until it moves away.
- **Toys:** a beach ball, a ball of yarn and a balloon on a string, with or without a companion. Drag and throw them, or click to knock them up. They spin, roll and bounce off windows, walls, creatures and each other, and a window you drag bats or carries them. Foxes chase and bat them, koi and dragons go after them. Pick which are out, their size and the gravity on the *Toys* page.
- **Weather:** snow piles up on window tops and the floor, slides off when it gets steep, and falls when you move the window. Rain splashes, leaves tumble and settle. Gusts of wind push all of it, the balloon and the butterflies; sweep the pointer or click to blow it about. On a pond the drops make rings instead. Like companions, toys and weather need a desktop video and are off on battery or when the Mac is hot.
- **Saving power:** each pause rule (battery, heat, hidden monitor) can be turned off in the popover's or the gallery's gear. The last frame stays on screen while paused.
- **Edge glow:** off by default; turn it on with the *Edge glow* tile in the popover. It follows Pulse, a local event bus that is not public yet, so Pulse and its hooks must be installed; without Pulse nothing shows. A slow blue drift means a coding agent or CI is running, an amber pulse that an agent waits for you, a red pulse (5 seconds) that a test or build just failed, and steady red (up to 5 minutes) that CI failed. Nothing glows when all is calm or during a Pulse focus session (`pulse focus start 50m`); macOS does not let apps read Do Not Disturb. *Show* on its page previews each color. You can set the thickness (2 to 6 points) and show it only on the monitor in use. It never takes clicks. On battery or when the Mac is hot the blue stands still, and with *Reduce motion* everything does.
- **Dev weather:** off by default; turn on *Follow my projects* on the *Weather* page, where *Show* plays each mood. A storm lasts about three minutes unless something passes first. It replaces your own weather only while something happens, and a Pulse focus session keeps the desktop calm. Like weather, it is off on battery or when the Mac is hot.
- **Daily recap:** off by default; turn it on and pick its time with the *Daily recap* tile, or right-click the menu bar icon and choose *Play Daily Recap*. The card stays for 25 seconds or until you close it, and waits while you are away, in a Pulse focus session or in a full-screen app. It reads the day from `pulse query`, on your Mac. *Count pull requests* is a separate switch: it asks GitHub through your own `gh`. *Name projects* hides repository names. On a day with nothing recorded, no card shows.
- **Settings (gear, the same in both places):** start at login, show in Dock and the pause rules. Move the app to its permanent folder, such as `/Applications`, before turning this on.

</details>

## How it works

macOS splits video wallpapers in two, so the app does too:

```mermaid
flowchart LR
    V(["Your video"]) --> D["Desktop player<br/><sub>a click-through window per monitor,<br/>just above the desktop</sub>"]
    V --> C["ffmpeg converts a copy<br/><sub>silent HEVC, 4K, padded to an hour</sub>"]
    C --> A["Aerials catalog<br/><sub>~/Library/…/aerials</sub>"]
    A --> I["Index.plist<br/><sub>which video each monitor's lock screen shows</sub>"]
    I --> L(["macOS plays it on the lock screen"])
    D --> S(["Moving desktop"])
```

- **Lock screen (macOS does the playing):** `loginwindow`, `WallpaperAgent` and `WallpaperAerialsExtension` play any HEVC `.mov` registered in the user's Aerials catalog. The app adds a converted copy there and sets it in `Index.plist`, backing both files up first.
- **Desktop (the app does the playing):** once you unlock, macOS pauses the Aerial on a still frame. So the app puts a borderless, click-through window on each monitor at `kCGDesktopWindowLevel + 1` and loops the video with `AVQueuePlayer` + `AVPlayerLooper`.

The full investigation is in [docs/report.md](./docs/report.md).

<details>
<summary><b>Where files go</b></summary>

<br>

| What | Where |
|---|---|
| Settings (desktop videos play from where they are) | `~/Library/Application Support/macos-video-wallpaper/settings.json` |
| Converted lock screen copies | `~/Library/Application Support/com.apple.wallpaper/aerials/videos/` |
| Backup copies of those (no extra space on APFS) | `~/Library/Application Support/macos-video-wallpaper/library/` |
| `Index.plist` and `entries.json`, saved before each lock screen change | `~/Library/Application Support/macos-video-wallpaper/backups/` |

Only videos a lock screen still uses keep a copy. When no monitor, Space or disconnected monitor uses one any more, the app deletes both copies and converts again if you pick it later. Copies with no file in My Videos (added with `vwall`) are kept. Your original file is never changed.

</details>

## Command line

```bash
swift build
.build/debug/vwall add <video> [--name <name>]
.build/debug/vwall list
.build/debug/vwall remove <name or id>
.build/debug/vwall restore                                      # also done each time the app starts
.build/debug/vwall lock <name or id> all | <display UUID>...    # set as those monitors' lock screen
.build/debug/vwall scene new <video> [--loop 2-30] [--focus 0.3,0.5] [--copy]
.build/debug/vwall scene make <video> [--trim 4-24] [--crossfade 1] [--height 1440] [--focus 0.3,0.5] [--lock]
.build/debug/vwall scene add <folder.wallpaperscene> night <video> [--copy]
.build/debug/vwall scene check <folder.wallpaperscene>
```

Scenes are folders holding a video, a loop range and a focus point: see [docs/scene-format.md](./docs/scene-format.md).

> [!TIP]
> Set `VWALL_ROOT` to a copy of the aerials folder to try the app or `vwall` without touching your real catalog or settings.

## Limits

Tested only on macOS 27. Lock screen videos are cropped to 16:9, lose their audio and have not been tested with HDR.

## Safety & undo

> [!IMPORTANT]
> The app backs up `Index.plist` and `entries.json` before every lock screen change. If you edit them by hand, back them up yourself first:
> `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` and `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json`.

**To undo everything:** in **System Settings › Wallpaper** pick any Apple wallpaper, remove the custom files from `~/Library/Application Support/com.apple.wallpaper/aerials/`, and run:

```bash
killall WallpaperAgent WallpaperAerialsExtension
```

## For developers

```text
Sources/WallpaperCore/   lock screen catalog, conversion, saved settings, scene format
Sources/VideoWallpaper/  menu bar app and desktop player
Sources/PulseKit/        client for Pulse, copied from its repository; do not edit it here
Sources/vwall/           command line for lock screen videos and scenes
Sources/RenderBench/     compares render pipelines (docs/render-pipeline.md)
Tests/                   swift test (uses a throwaway catalog)
packaging/               Info.plist and app icon (scripts/make-icon.swift draws it)
scripts/                 app build and test helpers
docs/                    investigation, test results, design, roadmap
```

What's next: the [feature roadmap](./docs/feature-roadmap.md).
