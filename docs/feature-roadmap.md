# Feature Roadmap

Features selected for the wallpaper app (2026-12-02), grouped by what they depend on.
Each item links to its GitHub issue.

---

## 0. Shared foundations (build once, used by many features)

> F1 is implemented by [Pulse](https://github.com/cubewin07/pulse) (private repo); this app only needs a subscriber. Where F1 details below differ from the Pulse spec, the spec wins.

| ID | Foundation | Used by |
|---|---|---|
| [F1](https://github.com/cubewin07/macos-video-wallpaper/issues/1) | **Event bus:** local Unix socket receiving newline-delimited JSON events (`build.fail`, `agent.waiting`, `git.commit`, `user.idle` …). Same schema as [anime-stage#2](https://github.com/cubewin07/anime-stage/issues/2) so one emitter feeds both apps. | Dev weather, edge glow, widgets, desktop pet, interactive, recap |
| [F2](https://github.com/cubewin07/macos-video-wallpaper/issues/2) | **Overlay window infra:** borderless, click-through `NSWindow` above normal windows (`.statusBar`/`.screenSaver` level), `canJoinAllSpaces` + `fullScreenAuxiliary`, one per display. | Edge glow, desktop pet |
| [F3](https://github.com/cubewin07/macos-video-wallpaper/issues/3) | **Render pipeline decision:** decided 2026-12-03 ([render-pipeline.md](./render-pipeline.md)): `AVPlayerLayer` while no effect is on; `AVPlayerItemVideoOutput` (4:2:0) → one Metal shader → `CAMetalLayer` while one is. Core Image and Core Animation filters were measured and rejected. | Window-aware, parallax, interactive, lighting, dev weather |
| [F4](https://github.com/cubewin07/macos-video-wallpaper/issues/4) | **Scene / pack format:** a scene = video(s) + time-of-day variants + effect mappings + widget theme + metadata (tags, loop point). | Per-Space, import, time-of-day, AI scenes, packs |
| [F5](https://github.com/cubewin07/macos-video-wallpaper/issues/5) | **Window geometry service:** `CGWindowListCopyWindowInfo` polling (window frames, focused app, full-screen detection). | Window-aware, desktop pet, power-aware playback, interactive |

---

## Phase 1: Solid playback core

- **[#6](https://github.com/cubewin07/macos-video-wallpaper/issues/6) Battery- and heat-aware playback.** Pause or lower the frame rate on battery, under thermal pressure (`ProcessInfo.thermalState`, or reuse iStats sensors), or when a full-screen window covers the display. Show the last frame instead of black.
- **[#7](https://github.com/cubewin07/macos-video-wallpaper/issues/7) Multi-monitor panorama.** One wide video spread across displays, mapped from `NSScreen` frames (physical arrangement), with per-display crop and a "mirror vs span" toggle.
- **[#8](https://github.com/cubewin07/macos-video-wallpaper/issues/8) Per-Space wallpaper.** Different scene per Space. Detect Space changes with `NSWorkspace.activeSpaceDidChangeNotification`; there is no public Space ID API, so identify Spaces heuristically and crossfade on switch.
- **[#9](https://github.com/cubewin07/macos-video-wallpaper/issues/9) Wallpaper studio / import pipeline.** Drag in a clip → trim → auto seamless loop (crossfade the tail into the head) → HEVC encode → per-display sizing → also export a lock screen–ready `.mov` + `entries.json` registration (reuse `vwall`).

## Phase 2: Scene intelligence

- **[#10](https://github.com/cubewin07/macos-video-wallpaper/issues/10) Time-of-day & real-weather scenes.** Dawn / day / dusk / night variants crossfaded by real sun position (compute locally from lat/long); rain variant from a weather API. **Built 2026-12-23:** `Sun` and `DayScenes` in the core, `SkyWatch` in the app. The place is the main city of the Mac's time zone unless the user enters one, so it needs no Location permission. Rain is off by default and asks open-meteo.com with the position rounded to 0.1 degree.
- **[#11](https://github.com/cubewin07/macos-video-wallpaper/issues/11) Screen-time aware lighting.** Evening warm/dim grade on top of the scene; late-night "wind down" scene. *Overlaps with #10. Implement both as one "scene clock" that outputs variant + color grade.* **Done 2026-12-03:** `SceneClock` in the core turns the user's evening, bedtime and wake times into `VideoEffects` and a preferred variant (`night` during the wind-down). Times come from a schedule, not the sun; #10 adds sun times and the other variants to the same clock.
- **[#12](https://github.com/cubewin07/macos-video-wallpaper/issues/12) Window-aware wallpaper.** Blur/dim behind the focused window; subtle zoom / reveal on uncovered regions. Needs F3 + F5. **Done 2026-12-06:** `WindowSnapshot.coverage`/`newlyUncovered`, `WindowAwareness` and `WindowReaction` in the core track per-display focused windows and uncovered areas, driving per-display `WindowEffect` parameters in `FrameRenderer` (cinema `backdrop` + ambient focus glow or `halo` style, 17-tap dual-ring blur, `Subtle`/`Balanced`/`Dramatic` presets). Off by default, tunable inline via "Adjust", and automatically disabled on battery, under serious thermal pressure, or while paused/locked.
- **[#13](https://github.com/cubewin07/macos-video-wallpaper/issues/13) Parallax depth wallpaper.** Split image/video into depth layers (Vision / Core ML depth estimation at import time) and shift slightly with cursor position.

## Phase 3: Dev weather

- **[#14](https://github.com/cubewin07/macos-video-wallpaper/issues/14) Dev weather (desktop).** Map F1 events → scene effects: rain intensity, glow, particle speed, color shift. Effects decay back to calm over time. **Built 2026-12-23:** `DevClimate` turns Pulse events into moods that rise and decay, `DevWeather.Mapping` turns moods into weather and a video look; a scene can bring its own mapping.
- **[#15](https://github.com/cubewin07/macos-video-wallpaper/issues/15) Edge glow overlay.** A thin 2–6px animated gradient along screen edges on the F2 overlay, so status stays visible when windows cover the desktop. States: calm / running / needs-attention / failed. **Done 2026-12-23:** `EdgeGlowController` listens to Pulse (F1) through `PulseKit`; `DevActivity` in the core picks the state; a Pulse focus session turns it off, and it can show only on the monitor in use.
- **[#16](https://github.com/cubewin07/macos-video-wallpaper/issues/16) Wallpaper-layer widgets.** Translucent clock, next meeting, focus timer and commit count rendered into the wallpaper layer (never above windows). Theme comes from the scene pack.

## Phase 4: Playful & interactive

- **[#17](https://github.com/cubewin07/macos-video-wallpaper/issues/17) Interactive wallpaper (implemented).** Clicks on the bare desktop trigger expanding refraction ripples, light bloom pulses, drifting sparks, or interactive **Spirit Fox**, **Koi Pond**, **Jellyfish**, **Butterflies**, and **Sky Dragon** companions. Uses a global mouse monitor (`ClickMonitor`) + fresh `CGWindowListCopyWindowInfo` hit-test (`WindowSnapshot.isDesktopClick`), routed to either `FrameRenderer`'s single-pass Metal shader (`Ripple` / `Bloom` / `Sparks`) or `CompanionStage` (`FoxCompanion`, `KoiCompanion`, `JellyfishCompanion`, `ButterflyCompanion`, and `DragonCompanion` on `desktopWindow + 2`, seeded per display for distinct colors, species/breeds, and autonomous movement patterns across monitors), auto-disabling on battery or serious heat. Toys (`ToyBox`) and weather (`WeatherSky`) share the same `CompanionWorld` and stage, and also run without a companion.
- **Desktop pet** (tracked in [anime-stage#3](https://github.com/cubewin07/anime-stage/issues/3)). An anime-stage sprite on the F2 overlay that walks window top edges / the Dock (F5), falls when its window closes, hides in full screen and reacts to F1 events. Share sprite assets and `Brain` logic with anime-stage if possible.

## Phase 5: Content & sharing

- **[#18](https://github.com/cubewin07/macos-video-wallpaper/issues/18) AI-generated scenes.** Prompt → looping video, auto-generate day/night variants, then run through the #9 pipeline.
- **[#19](https://github.com/cubewin07/macos-video-wallpaper/issues/19) Shareable wallpaper packs.** `.wallpaperpack` = F4 bundle (videos, variants, effect mappings, widget theme). Import/export + validation.

---

## Later: Daily recap & journal integration ([#20](https://github.com/cubewin07/macos-video-wallpaper/issues/20))

Not always on as the wallpaper. The wallpaper stays free for other scenes.

- **Daily recap moment:** at a set time (e.g. end of workday), or on demand, play a short recap scene: today's commits, PRs, focus time and journal highlights. Could also be pushed to the lock screen as a one-off `.mov`. **Built 2026-12-24:** `DailyRecap` (when it is due) and `RecapContent` (what it says) in the core, `DayHistory` runs `pulse query --summary` (Pulse 0.4 or later) and, if switched on, `gh search prs`; `RecapController` shows the card. Not built: the lock screen `.mov`, and journal highlights, which need the journal app.
- **Journal app integration:** the journal app owns goals and site blocking ("unblock X after a commit / merged PR / N focus hours"). The wallpaper app only **consumes** goal events over F1 (`goal.progress`, `goal.unlocked`) and celebrates or shows progress. Blocking logic stays out of this app. Waiting: nothing publishes `journal/goal/*` yet, and Pulse's spec does not say what those events hold.

---

## Later: Ambience, wellbeing & history

Added 2026-12-03. Not scheduled (`phase:later`).

- **[#21](https://github.com/cubewin07/macos-video-wallpaper/issues/21) Audio-reactive desktop.** Brightness and a minimal spectrum bar follow system audio. Needs F3.
- **[#22](https://github.com/cubewin07/macos-video-wallpaper/issues/22) Break nudges.** An ambient cue (lantern, bird, soft green edge glow) after sitting too long. Needs presence events and #15.
- **[#23](https://github.com/cubewin07/macos-video-wallpaper/issues/23) Dev soundscape.** Ambient audio layers that follow dev events. Needs Pulse.
- **[#24](https://github.com/cubewin07/macos-video-wallpaper/issues/24) Day timelapse.** A 60-second video of the day with a commit / focus timeline. Off by default; privacy controls come first. Uses #9 and Pulse history; plays in #20.

---

## Suggested order

1. F2 + F5 + #6 (cheap, makes everything else safe to run all day)
2. F4 + #9 (needed to get good content in)
3. F3 decision → #10/#11 scene clock
4. F1 → #14 + #15 → #16
5. #8, #7, #12, #13
6. #17, desktop pet (anime-stage#3)
7. #18, #19, #20
8. #21, #22, #23, #24 (unscheduled)
