# CLAUDE.md — macos-video-wallpaper

Clean-room macOS custom video wallpaper & animated lock-screen project (Swift 6, AppKit + AVFoundation). Read [`AGENTS.md`](./AGENTS.md) for the full agent contract and [`docs/report.md`](./docs/report.md) for the observed macOS internals.

## Current State

- Lock screen playback tested on **macOS 27.2.1 (26B131)**, per monitor via System Settings.
- `Sources/VideoWallpaper` is a menu bar app (per-monitor desktop videos, lock screen per monitor, start at login); `Sources/WallpaperCore` is shared with `vwall`. What is untested: end of section 7 in the report.
- Design: lock screen and desktop videos are chosen separately. The app sets each monitor's lock screen by writing `Index.plist` (`LockScreenEdit`, backed up first) and deletes converted copies no lock screen uses (`Library.removeUnused`). See sections 6 and 7 of [`docs/report.md`](./docs/report.md). Lock screen work is on `feature/lock-screen-picker`, stacked on `feature/evening-lighting`.
- Desktop videos pause on battery, under serious thermal pressure, and on a monitor fully hidden by windows (issue #6, each switchable). `WindowGeometry` (#5) reads the window list once a second without Screen Recording permission.
- Small roadmap features go on `feature/power-aware-playback` (PR #26, stacked on #25). A panorama (#7) spreads one video across the chosen monitors (`panoramaDisplays`, nil = all) with one `AVQueuePlayer` driving a layer per window; `Panorama.fit`/`bestSpan` say how well it fits. `OverlayWindows` (#2) gives each monitor a click-through layer above apps at level 25. The edge glow (#15) on `feature/edge-glow` uses it: `DevActivity` in the core turns Pulse events into a look (the mapping is agreed on in `docs/consumers.md` of the `pulse` repo; keep both the same), `EdgeGlowController` holds the `PulseKit` connection and the windows (`Sources/PulseKit` is an exact copy from the private `pulse` repo: change it there, then copy it), `EdgeGlowFrame` draws. Pulse not running is normal: show nothing, never an error. The scene format (#4, `docs/scene-format.md`) is on `feature/scene-format`, stacked on #26: `WallpaperScene` + `SceneMedia` in the core, `vwall scene new|check`, and the player plays a scene folder's loop range and focus. The studio (#9) is on `feature/wallpaper-studio`, stacked on that: `Studio.make` (trim, crossfade loop, HEVC, optional lock copy), `vwall scene make`, and the gallery's "New Scene…" sheet. The render pipeline (#3, `docs/render-pipeline.md`) is on `feature/render-pipeline`, stacked on the studio: `AVPlayerLayer` while `Player.effects` is neutral, else `FrameRenderer` (Metal, 4:2:0) via `EffectSource`; `render-bench` is the spike tool. Evening lighting (#11) is on `feature/evening-lighting`, stacked on the render pipeline: `SceneClock` turns the evening, bedtime and wake times into `Player.effects` and the `night` variant during the wind-down, checked each minute. Window-aware wallpaper (#12) is on `feature/window-aware`: `WindowGeometry` feeds `WindowReaction` per display to drive `WindowEffect` (cinema backdrop + focus glow or halo blur/dim, plus uncovered-region zoom/reveal) in `FrameRenderer`, auto-disabling on battery or serious thermal pressure and pausing window polling while locked/inactive. Companions (#17, `Sources/WallpaperCore/Companions`) live in one `CompanionWorld` across monitors (global top-left points, fixed 120 Hz steps) with window ledges, pointer play, drag and throw (`GrabPanel`, `CompanionHand`; `CompanionWorld.collision` stops thrown bodies at windows). `CompanionPreview` can be played with in the inspector. `feature/companion-polish` (stacked on `feature/companion-ui`): held creatures dangle, bells wobble, thrown ones knock siblings; every way a drag can end without a mouse-up must go through `CompanionStage.dropHand`. Toys (`feature/desktop-toys`: `ToyBox`, `DeskToy`, `ToyCord`) and weather (`feature/desktop-weather`, stacked on it: `WeatherSky`, `DeskWind`) live in the same `CompanionWorld` and `CompanionScene`, with or without a companion (`CompanionPopulation.style` nil), and `CompanionStage` keeps them when the companion changes. Creatures meet toys through `CompanionBody` and `bump`; `world.air(at:)` is the wind plus the pointer's draught. A fox must tire of a toy (`boredLeft`), or one stuck beside a window keeps it there. Draw many small pieces one by one: a single path across the screen was 2.5 to 3.5 times slower. The popover is monitor cards plus nine tiles; the gallery is monitors, a Videos/Companions/Effects shelf and an inspector. UI rules: selecting a card never changes the desktop (switches, *Set* buttons, drops and double-clicks do); monitors are named with `GalleryStore.title`; `GalleryStore.side` (desktop or lock screen) decides what the stage and inspector set first; shared rows are in `Components.swift`. `VWALL_SNAPSHOT_DIR` (with `VWALL_ROOT`) renders companions, popover, gallery and studio to PNG and quits; `VWALL_SNAPSHOT_ONLY` is a regex on file names, so run several at once. `feature/first-batch` (on `feature/desktop-weather`, with edge glow merged in) adds dev weather (#14: `DevClimate`/`DevWeather.Mapping`, `DevWeatherController`) and day scenes (#10: `Sun`, `DayScenes`, `SkyWatch`). `feature/daily-recap` (on `feature/first-batch`) adds the daily recap (#20: `DailyRecap`, `DayHistory`, `RecapController`); it runs the `pulse` command only when it plays, so it needs no connection, and an old or missing Pulse only shows on its page. `AppModel.applyLook` is the one place that puts evening lighting, the sky and dev weather together. Next: the rest of `docs/feature-roadmap.md`.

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

# Live wallpaper subsystem logs (admin accounts only; otherwise scripts/watch-video.sh) (without CoreMedia frame spam; note /usr/bin/log in zsh!)
/usr/bin/log stream --predicate 'subsystem == "com.apple.wallpaper" AND subsystem != "com.apple.coremedia" AND subsystem != "com.apple.xpc"' --style compact

# SwiftPM builds (use /tmp scratch path if in-tree .build hits disk I/O errors)
swift build --scratch-path /tmp/macos-video-wallpaper-build
swift test --scratch-path /tmp/macos-video-wallpaper-build

# Packaged app in dist/ (VWALL_ROOT=<copy of aerials folder> isolates it from real data)
scripts/make-app.sh
```

## Invariants & Gotchas

- **Unsandboxed, no `sudo`:** Never touch `/Library/Application Support/com.apple.idleassetsd/`. Always back up `Index.plist` and `entries.json` before editing.
- **`zsh` builtin trap:** `log` is a `zsh` builtin; always invoke `/usr/bin/log`.
- **Silent HEVC + 1-hour duration:** Lock-screen `.mov` files should be silent (`0` audio tracks) HEVC (`hvc1`). Pad to ~3600 s (`vwall`, or `scripts/pad.py` by hand) (repeated edit-list entries, no copied frames); unpadded test clips showed black. Passthrough export of an `AVMutableComposition` copied the frames in testing.
- **Nested binary plist:** `Choices[0].Configuration` inside `Index.plist` is a binary plist `Data` blob (`{"assetID": "<UUID>"}`), not a plain dictionary.
- **Desktop window level:** Place desktop `AVPlayerLayer` windows at `Int(CGWindowLevelForKey(.desktopWindow)) + 1` (`-2147483622`), with `ignoresMouseEvents = true`, and pause players on `com.apple.screenIsLocked`.
- **Remote manifest refreshes:** `WallpaperAerialsExtension` periodically refreshes `entries.json` (`com.apple.wallpaper.aerial.plist`); re-verify/re-upsert custom entries on app launch.
