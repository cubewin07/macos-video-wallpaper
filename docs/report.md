# How macOS Aerials & Third-Party Video Wallpapers Work (Investigation Report)

**Observed System:** macOS `27.2.1` (Build `26B131`)  
**Observed Reference Behavior:** Wallper v1.13.1 (`LSMinimumSystemVersion: 14.6`)  
**Method:** Read-only observation, live `/usr/bin/log stream` + filesystem watcher, and before/after diffs (no binary patching, no SIP changes, no third-party code/assets copied).

---

## 1. Plain-Language Explanation of the Mechanism

Playing a custom video on **both** the desktop and the macOS lock screen uses two completely separate mechanisms working together:

1. **Lock Screen (and the paused Desktop fallback) — Native macOS Aerials Pipeline:**  
   macOS stores user-scoped aerial wallpaper assets and manifests in the user-writable directory `~/Library/Application Support/com.apple.wallpaper/aerials/`. Without `sudo` or modifying `/Library/Application Support/com.apple.idleassetsd/`:
   - The video is transcoded into a **silent, 4K HEVC (`.mov`)** file (`hvc1`, 0 audio tracks).
   - That clip is wrapped in a QuickTime `.mov` with **hundreds of repeated track-segment references** (`AVAssetTrack.segments`, ~1 hour total duration, adding only ~1.4–3.5 KB of metadata over the single-clip `.mov`) and written to a custom UUID slot:  
     `~/Library/Application Support/com.apple.wallpaper/aerials/videos/<UUID>.mov` (observed slot: `BD000000-0000-4000-8000-000000000010.mov`).
   - A matching PNG thumbnail is written to `~/Library/Application Support/com.apple.wallpaper/aerials/thumbnails/<UUID>.png`, and a custom category/asset entry is injected into `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` pointing to those `file://` URLs.
   - `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` is updated so macOS points `AllSpacesAndDisplays.Idle` (and desktop/display entries) to `com.apple.wallpaper.choice.aerials` with `assetID = <UUID>`, and `WallpaperAgent` / `WallpaperAerialsExtension` are restarted so `launchd` immediately respawns them and reloads `Index.plist` + `entries.json`.
   - Because `<UUID>` is now a first-class native Aerial entry, it appears in **System Settings > Wallpaper**, and `loginwindow` + `WallpaperAgent` + `WallpaperAerialsExtension` natively animate it whenever the screen is locked.

2. **Continuous Desktop Playback — App-Owned Borderless Desktop Windows:**  
   Natively, `WallpaperAerialsExtension` only animates aerials in `'locked'` or `'idle'` (screen saver) presentation modes; once unlocked to `'default'` (desktop) mode, `WallpaperAerialsExtension` ramps down (`RAMP-DOWN`) and pauses (`timebase rate 0.00`), showing a static frame (`MoveStillLayerOnTop`).  
   To keep the desktop moving continuously, a desktop player app creates one borderless window per display at `CGWindowLevel = -2147483622` (`kCGDesktopWindowLevel + 1`, sitting immediately above macOS's paused `WallpaperAgent` surface and below desktop icons) and loops a 1080p downscaled copy using `AVPlayer`.  
   When that app quits, its `-2147483622` windows vanish, revealing the underlying native `WallpaperAerialsExtension` frame—so the wallpaper stays in place on the desktop and still animates on the lock screen, but stops animating on the desktop.

### Architecture Diagram

```mermaid
flowchart TD
    APP["Desktop Wallpaper App (User Process)"] -->|"1. Transcodes 1080p MP4"| SC["App Support / Scaled/*.mp4"]
    APP -->|"2. Renders borderless windows (layer -2147483622)"| DSK["Live Desktop Playback (Stops when app quits)"]

    APP -->|"3. Transcodes silent 4K HEVC .mov"| LSC["App Support / LockScreenCache/*.mov"]
    APP -->|"4. Writes 1-hr segment-looped .mov + .png + entries.json"| AER["~/Library/Application Support/com.apple.wallpaper/aerials/"]
    APP -->|"5. Writes assetID & restarts agent"| IDX["~/Library/Application Support/com.apple.wallpaper/Store/Index.plist"]

    IDX -->|"Reloaded on respawn"| WA["WallpaperAgent (launchd: com.apple.wallpaper.agent)"]
    AER -->|"Catalog + file:// media"| WAE["WallpaperAerialsExtension.appex"]
    WA <-->|"XPC (Presentation Mode: default / locked / idle)"| WAE
    LW["loginwindow"] -->|"Take Assertion: locked"| WA
    WAE -->|"Renders static frame on unlock"| DSKBG["Static Desktop Fallback (Persists after app quits)"]
    WAE -->|"Plays 3840x2160 video on lock"| LOCK["Animated Lock Screen"]
```

---

## 2. Findings by Question

### Q1. Where Videos Are Stored & How They Register with macOS

| Purpose | Exact Path | Observed Details |
| :--- | :--- | :--- |
| **Raw downloaded desktop videos** | `~/Library/Application Support/Wallper/Videos/<UUID>.mp4` | e.g., `78B58191-5C56-4196-9C4F-1A5B98DFD72B.mp4` (`22,776,245` B, `3840x2160`, `avc1`, 60 fps, 12.17 s); `9e35a86d-...mp4` (`53,364,373` B, 30.07 s, `avc1`, 1 audio track). |
| **Desktop playback cache** | `~/Library/Application Support/Wallper/Scaled/<hash>@1080.mp4` | e.g., `be377bb15av2@1080.mp4` (`21,542,260` B, `1920x1080`, `hvc1`, 60 fps). Held open by the desktop player (`lsof`). |
| **Lock-screen single-clip cache** | `~/Library/Application Support/Wallper/LockScreenCache/<UUID>.mov` | e.g., `78B58191-...mov` (`12,828,176` B, `3840x2160`, `hvc1`, 60 fps, 0 audio, 1 segment, 12.17 s). |
| **macOS registered Aerial video** | `~/Library/Application Support/com.apple.wallpaper/aerials/videos/BD000000-0000-4000-8000-000000000010.mov` | Overwritten in-place (`12,831,716` B, `3840x2160`, `hvc1`, 60 fps, **296 segments** = `3601.33 s`). Only `3,540` B larger than the 12.17 s source `.mov`. |
| **macOS registered thumbnail** | `~/Library/Application Support/com.apple.wallpaper/aerials/thumbnails/BD000000-0000-4000-8000-000000000010.png` | Overwritten in-place (`437,228` -> `488,016` B). |
| **macOS user Aerial manifest** | `~/Library/Application Support/com.apple.wallpaper/aerials/manifest/entries.json` | Adds custom category `BD000000-0000-4000-8000-000000000001`, subcategory `BD000000-0000-4000-8000-000000000002`, and asset `BD000000-0000-4000-8000-000000000010`. Paired with `TVIdleScreenStrings.bundle`. |
| **macOS wallpaper store** | `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` | Sets `Provider = "com.apple.wallpaper.choice.aerials"` and binary-plist `Configuration = {"assetID": "BD000000-0000-4000-8000-000000000010"}`. |
| **Apple system Aerials (Untouched)** | `/Library/Application Support/com.apple.idleassetsd/` | Owned by `root:admin`/`root:wheel`. `Aerial.sqlite` (137 assets) and `Customer/entries.json` (137 assets) are **not modified**. |

**Why lock-screen apply takes longer than desktop apply:**  
Live filesystem tracing showed the desktop 1080p copy was transcoded in ~4 seconds and played immediately, whereas ~17 seconds later the silent 4K HEVC `.mov` finished transcoding into `LockScreenCache/`, followed by writing the 1-hour multi-segment `.mov`, updating `entries.json` + `Index.plist`, and restarting `WallpaperAgent`.

---

### Q2. What Drives Lock Screen Playback

macOS itself drives lock screen playback—the third-party app is **not** involved at lock time:
1. When locking (`Ctrl+Cmd+Q`), `loginwindow` sends an XPC message to `WallpaperAgent` (`com.apple.wallpaper.agent`): `Take Assertion <id>: locked`.
2. `WallpaperAgent` switches `Presentation mode did change: 'default' -> 'locked'`, disables desktop effects calculations, and allocates offscreen windows via `LayerMultiplexer` for each display.
3. `WallpaperAgent` forwards `update: Presentation Mode: 'default' -> 'locked'` over XPC to `WallpaperAerialsExtension.appex` (`com.apple.wallpaper.extension.aerials`).
4. `WallpaperAerialsExtension` spawns `VideoPlayer` instances, creates a `3840x2160` decode session (`video-sample-reader`), and plays the registered `.mov`.
5. Confirmed after quitting the app: `WallpaperAgent` and `WallpaperAerialsExtension` stay alive under `launchd` and continue handling lock/unlock cycles normally.

---

### Q3. What Drives Desktop Playback & Why It Stops on Quit

- **Desktop playback is owned directly by the app process.**
- `CGWindowListCopyWindowInfo` showed two onscreen `1920x1080` windows at **`layer = -2147483622`** (`CGWindowLevelForKey(.desktopWindow) + 1`, where `kCGDesktopWindowLevel = -2147483623`).
- `lsof` and CoreMedia logs (`FigFilePlayer`, `FIQCA`, `LayerSync`) confirmed it plays `Scaled/*.mp4` inside those windows via `AVPlayer`.
- No LaunchAgents (`~/Library/LaunchAgents`, `/Library/LaunchAgents`), LaunchDaemons, embedded helper bundles (`Contents/Library`), or BTM login items (`sfltool dumpbtm`) were present.
- **When the app quits:** its `-2147483622` windows vanish, uncovering `WallpaperAgent` / `WallpaperAerialsExtension`'s native desktop wallpaper underneath. In `'default'` presentation mode, `WallpaperAerialsExtension` keeps its `FigVideoQueue` paused (`rate = 0.00`, `MoveStillLayerOnTop`), leaving the static frame visible on the desktop without animating.

---

### Q4. Multi-Monitor Lock Screen Behavior & Per-Display Feasibility

**Why the observed app plays the same video on both lock screens:**
1. **Single registered slot:** Even when two different videos are active on Monitor 1 and Monitor 2 on the desktop, only **one** `assetID` (`BD000000-0000-4000-8000-000000000010`) is registered for lock screen use.
2. **`AllSpacesAndDisplays.Idle` in `Index.plist`:** `Index.plist` places lock screen / screen saver configuration under `AllSpacesAndDisplays` (`Type = "idle"`, `Idle.Content.Choices[0].Configuration.assetID = BD000000-...`). Both displays resolve to the exact same `ChoiceDescriptor`.
3. **Zeroed `pointsOfInterest` and simultaneous `0.000000` start:** During lock, `WallpaperAerialsExtension` created two `VideoPlayer` instances (`[FE8A3A32]` and `[EF4E4703]`), one per display offscreen window, and **both** started at `Start timebase at 0.000000`. Comparing `entries.json` entries:
   - **Apple built-in Aerial (`Monument Valley, Utah`):** `"pointsOfInterest": { "0": "M012_C065_0", "150": "M012_C065_150", "180": "M012_C065_180" }` (and 240s+ clips at 239.76 fps).
   - **Custom Aerial (`Cat Pond`):** `"pointsOfInterest": { "0": "CUSTOM_000010_0" }` (only one timestamp at `0`).

**Are per-display lock screen videos (or different offsets) possible?**
- **Separate videos per display (`Index.plist` — Untested):** `Index.plist` *does* contain per-display `Displays.<DisplayUUID>.Idle` dictionaries alongside `Displays.<DisplayUUID>.Desktop` (`Type = "individual"`), and `Wallpaper.framework` includes `WallpaperUserSettings.perDisplaySpace` / `useAsDesktopAndIdle`. However, in our observed `Index.plist`, `AllSpacesAndDisplays.Idle` (`Type = "idle"`) was present and System Settings (`Wallpaper.appex`) normally manages Lock Screen / Screen Saver globally. Whether `WallpaperAgent` honors distinct `assetID`s inside `Displays.<UUID>.Idle` when `AllSpacesAndDisplays` is removed—or falls back to a single shared `Idle` choice—**was not tested yet** and is the top item to verify next.
- **Different segments/offsets of the same video per display (Inferred):** `WallpaperAerialsExtension` instantiates a separate `VideoPlayer` per display, and Apple's `entries.json` supplies multiple `pointsOfInterest` offsets (`"0"`, `"150"`, `"180"`, etc.) while the custom entry supplies only `"0"`. *(Inferred, not directly measured against a built-in Apple aerial lock cycle.)*

---

### Q5. macOS Version Compatibility & What Could Break

- **Confirmed working on:** macOS 14.6+ through **macOS 27.2.1 (`26B131`)** (`WallpaperMac-313.1.14.401`). The `Store/Index.plist` + `com.apple.wallpaper/aerials/` architecture was introduced in macOS 14 Sonoma (`SonomaFirstRunMigrationPerformed = 1`, `StoreIndexMigrationVersion = 10`).
- **Version-specific notes:** `WallpaperAerialsExtension` references `resources-config-27-2.plist` and periodically checks for remote manifest updates (`com.apple.wallpaper.aerial.plist`).

---

## 3. Observed Evidence Excerpts

### Live Filesystem Events (Apply Cycle)
```text
11:43:45 CREATED .../Wallper/Videos/78B58191-5C56-4196-9C4F-1A5B98DFD72B.mp4 size=22776245
11:43:48 CREATED .../Wallper/Scaled/.be377bb15av2@1080.mp4 size=0
11:43:52 CREATED .../Wallper/Scaled/be377bb15av2@1080.mp4 size=21542260
11:44:09 CREATED .../Wallper/LockScreenCache/78B58191-5C56-4196-9C4F-1A5B98DFD72B.mov size=12828176
11:44:09 MODIFIED .../com.apple.wallpaper/Store/Index.plist size=2026->4103
11:44:09 MODIFIED .../com.apple.wallpaper/aerials/manifest/entries.json size=196005->195995
11:44:09 MODIFIED .../com.apple.wallpaper/aerials/thumbnails/BD000000-0000-4000-8000-000000000010.png size=437228->488016
11:44:09 MODIFIED .../com.apple.wallpaper/aerials/videos/BD000000-0000-4000-8000-000000000010.mov size=31486627->12831716
11:44:10 MODIFIED .../com.apple.wallpaper/Store/Index.plist size=4103->2070
```

### `entries.json` Diff (Slot Reused In-Place)
```diff
-      "accessibilityLabel": "Winter Forest",
+      "accessibilityLabel": "Cat Pond",
       "categories": [
         "BD000000-0000-4000-8000-000000000001"
       ],
       "id": "BD000000-0000-4000-8000-000000000010",
       "includeInShuffle": true,
-      "localizedNameKey": "Winter Forest",
+      "localizedNameKey": "Cat Pond",
       "pointsOfInterest": {
         "0": "CUSTOM_000010_0"
       },
```

### `Index.plist` Decoded Choice Payload
```json
"Provider": "com.apple.wallpaper.choice.aerials",
"Configuration": {
  "assetID": "BD000000-0000-4000-8000-000000000010"
}
```

### `AVURLAsset` Track Inspection
- Single-clip `.mov` (`LockScreenCache`): `duration: 12.1667s`, `3840x2160`, `60.0 fps`, `codecs=["hvc1"]`, `segments=1` (`12,828,176` B)
- Registered `.mov` (`aerials/videos/`): `duration: 3601.3333s`, `3840x2160`, `60.0 fps`, `codecs=["hvc1"]`, `segments=296` (`12,831,716` B)

### Live Lock / Unlock Log Sequence
```text
11:46:14.287 loginwindow[640] Take Assertion 328: locked
11:46:14.288 WallpaperAgent[59115] Presentation mode did change: 'default' -> 'locked'
11:46:14.290 WallpaperAerialsExtension[59116] [FE8A3A32]: Play Action: Switch to .rampingUp
11:46:14.291 WallpaperAerialsExtension[59116] [EF4E4703]: Play Action: Switch to .rampingUp
11:46:14.322 WallpaperAerialsExtension[59116] [EF4E4703]: Start timebase at 0.000000
11:46:14.324 WallpaperAerialsExtension[59116] [FE8A3A32]: Start timebase at 0.000000
11:46:31.482 WallpaperAgent[59115] Presentation mode did change: 'locked' -> 'default'
11:46:31.485 WallpaperAerialsExtension[59116] [FE8A3A32]: Pause Action: Switch to .beginRampingDown
11:46:31.485 WallpaperAerialsExtension[59116] [EF4E4703]: Pause Action: Switch to .beginRampingDown
```

---

## 4. Minimal Proof-of-Concept Plan

### Part A: Registering a Custom Looping Video for Lock Screen
1. **Encode a silent HEVC `.mov` + PNG thumbnail:**
   - Encode source video to silent HEVC (`hvc1`, `0` audio tracks).
   - Use `AVMutableComposition` to append the clip's time range repeatedly up to ~3600 seconds (1 hour) and export with `AVAssetExportPresetPassthrough` (so QuickTime stores repeated edit-list segment references without duplicating media frames).
   - Extract frame 0 as a PNG thumbnail.
2. **Stage files in `~/Library/Application Support/com.apple.wallpaper/aerials/`:**
   - Write `<ASSET_UUID>.mov` to `aerials/videos/` and `<ASSET_UUID>.png` to `aerials/thumbnails/`.
   - Ensure `aerials/manifest/TVIdleScreenStrings.bundle` exists (copy from `/Library/Application Support/com.apple.idleassetsd/Customer/TVIdleScreenStrings.bundle` if missing).
   - Read `aerials/manifest/entries.json` (fallback to `/Library/Application Support/com.apple.idleassetsd/Customer/entries.json`), upsert a custom category in `"categories"` and your asset in `"assets"` using `file://` URLs for `previewImage` and `url-4K-SDR-240FPS`.
3. **Update `Store/Index.plist` and reload `WallpaperAgent`:**
   - Encode `{"assetID": "<ASSET_UUID>"}` as a binary plist `Data` blob (`PropertyListSerialization.data(fromPropertyList:format:.binary)`).
   - Back up `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`, set `Choices[0].Provider = "com.apple.wallpaper.choice.aerials"` and `Choices[0].Configuration = <binary plist Data>` on `AllSpacesAndDisplays.Idle` (and display/space entries as needed), write atomically, then run:
     ```bash
     killall WallpaperAgent WallpaperAerialsExtension
     ```

### Part B: Swift/AppKit Desktop Playback Window
```swift
import AppKit
import AVFoundation

final class DesktopVideoController {
    private var windows: [NSWindow] = []
    private var loopers: [AVPlayerLooper] = []
    private var players: [AVQueuePlayer] = []

    func start(videoURL: URL) {
        stop()
        // Also observe NSApplication.didChangeScreenParametersNotification to rebuild on monitor changes,
        // and com.apple.screenIsLocked / screenIsUnlocked to pause decoding while locked.
        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false,
                screen: screen
            )
            let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
            window.level = NSWindow.Level(rawValue: desktopLevel + 1) // -2147483622
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.isReleasedWhenClosed = false

            let asset = AVURLAsset(url: videoURL)
            let item = AVPlayerItem(asset: asset)
            let player = AVQueuePlayer()
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            let looper = AVPlayerLooper(player: player, templateItem: item)

            let playerLayer = AVPlayerLayer(player: player)
            playerLayer.videoGravity = .resizeAspectFill
            playerLayer.frame = NSRect(origin: .zero, size: screen.frame.size)
            playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]

            let hostView = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            hostView.wantsLayer = true
            hostView.layer = playerLayer
            window.contentView = hostView

            window.orderBack(nil)
            player.play()

            windows.append(window)
            loopers.append(looper)
            players.append(player)
        }
    }

    func stop() {
        players.forEach { $0.pause() }
        windows.forEach { $0.close() }
        players.removeAll()
        loopers.removeAll()
        windows.removeAll()
    }
}
```

---

## 5. Risks, Permissions & How to Undo

- **Permissions:** No `sudo` or SIP changes required. App must run **unsandboxed** (or obtain user folder access) to write `~/Library/Application Support/com.apple.wallpaper/`.
- **Fragility:** `WallpaperAerialsExtension` refreshes `entries.json` periodically (`com.apple.wallpaper.aerial.plist`), and macOS updates can change `StoreIndexMigrationVersion` (`10`) or overwrite `entries.json`. Custom `.mov` files log a benign `WallpaperMediaAnalysisService` (`MADMLEnhancementRequest error`) warning but still play normally when encoded as valid HEVC (`hvc1`).
- **Undo:** Pick any built-in wallpaper in **System Settings > Wallpaper**, remove custom files/entries from `~/Library/Application Support/com.apple.wallpaper/aerials/`, and run `killall WallpaperAgent WallpaperAerialsExtension`.

---

## 6. Own-Clip Test Results (2026-12-03, macOS 27.2.1 `26B131`, two 1920x1080 displays)

### Desktop player (`Sources/DesktopPlayer`)
- **Observed:** one window per display at layer `-2147483622`, below Finder's desktop icons; loops; windows disappear on quit.
- **Observed (log):** pauses on lock and resumes on unlock. Starting the screen saver also posted a lock notification; playback resumed only after both had ended.
- **Not confirmed:** visible playback across Space switches and full screen, the screen saver notification on its own, display sleep.

### Lock screen with our own clip
All clips were silent HEVC Main 10 `hvc1`, 3840x2160, `testsrc2` pattern. "Black" is what the user saw.

| # | Format | Playable length | Result |
|---|---|---|---|
| 1 | 30 fps, ~20 Mbps, video range | 20 s | Black after first unlock |
| 2 | 30 fps, ~20 Mbps, video range | 300 s (frames copied) | Black |
| 3 | 60 fps, ~8 Mbps, full range | 13 s | Black |
| control | Our catalog entry linked to the existing working `.mov` | 3600 s | Worked (2 locks) |
| 4 | 60 fps, ~8 Mbps, full range | 3601 s (13 s x 277 edit-list entries) | Worked (3 locks of about 22-37 s) |

- **Observed:** between #3 and #4 the intended change was the edit-list padding, and #4 worked.
- **Observed:** `lsof` showed the extension holding our file open in failing runs too, so an open file does not prove it is on screen.
- **Not tested:** padded 30 fps or higher bitrate; why short files go black; five locks with #4; sleep, restart, monitor reconnect, new Space.

### Corrections and gotchas
- `ffprobe` and `AVAssetTrack` reported the padded reference file as 12.95 s with one segment. Its `mvhd` duration (3600.1 s) and `elst` atom (278 entries) show the padding.
- `AVAssetExportPresetPassthrough` on a repeated `AVMutableComposition` (section 4, Part A) **copied the frames** here: a 20 s, 50 MB clip became 9 GB. `AVMutableMovie.insertTimeRange(copySampleData: false)` produced a broken file. `scripts/pad.py` repeats the `elst` entry instead (about 3 KB added).
- Changing the asset's `url-4K-SDR-240FPS` did not change which file the extension opened after one restart. **Inferred:** it resolves `videos/<assetID>.mov`.
- `/usr/bin/log stream` and `log show` fail for a non-admin account. `scripts/watch-video.sh` records lock state and open video files instead.

### Reproduce
```bash
ffmpeg -f lavfi -i testsrc2=size=3840x2160:rate=60 -t 13 \
  -vf scale=in_range=tv:out_range=pc,format=p010le \
  -c:v hevc_videotoolbox -profile:v main10 -color_range pc -g 60 -bf 0 -b:v 8M \
  -tag:v hvc1 -video_track_timescale 600 -an tmp/clip.mov
ffmpeg -ss 1 -i tmp/clip.mov -frames:v 1 -vf scale=900:506 -pix_fmt rgb24 tmp/thumb.png
python3 -I scripts/pad.py tmp/clip.mov tmp/clip-1h.mov
# back up entries.json and Index.plist first
python3 -I scripts/test1.py add tmp/clip-1h.mov tmp/thumb.png   # undo: test1.py remove
killall WallpaperAgent WallpaperAerialsExtension
```

### Per-monitor lock screen video (same day)
- **Setup:** two padded clips registered; a different one chosen for each monitor in System Settings > Wallpaper. `Index.plist` was not edited by hand.
- **Observed (user):** the two lock screens showed the two different videos.
- **Observed (`Index.plist`, `lsof`):** each monitor's `Desktop` entry named its own clip; every `Idle` entry, including `AllSpacesAndDisplays`, still named another asset. Both clips were open while locked.
- **Conclusion for this Mac:** the lock screen followed the per-display `Desktop` choice, not `Idle`. This supersedes the `Idle` hypothesis in section 2, Q4. Version 1 does not need to write `Index.plist`.
- **Also observed:** each Space keeps its own choice and had to be set separately.
- **Not tested:** "Show on all Spaces", other Macs and macOS versions.

### Later checks (same day)
- **Observed (user):** the video still played after sleep and wake. A video could be set on another Space by choosing it from that Space.
- **Observed (user):** a clip registered with `vwall add` (a generated 20 s night scene) played; `vwall` had padded it to 3600 s.
- **Not tested:** restart, monitor reconnect, catalog refresh or macOS update, real camera or HDR footage.

---

## 7. Design Adopted After Testing

Two independent paths, so two monitors can show four different videos:

| Path | What the app does | Who plays it |
|---|---|---|
| Lock screen | Converts, pads and registers the video; the user chooses it per monitor in System Settings > Wallpaper | macOS, app not required |
| Desktop | Plays the user's file in its own window above the wallpaper | The app, only while running |

- The app does not write `Index.plist`. This replaces the `Index.plist` step in section 4.
- **Observed (user):** with the desktop player running a test pattern (one video), the desktop showed the pattern and the lock screen showed only the wallpaper video.
- **Not tested:** the same with a different desktop video on each monitor.
- Settings previews the lock screen video, not what the desktop player shows.
- Conversion uses `ffmpeg` (`Sources/WallpaperCore/Encode.swift`), the encoder the working format was verified with. This is a temporary exception to the public-API-only rule.

Usage is in the [README](../README.md).

Build order: (1) one desktop video per monitor, remembered; (2) re-add missing videos at launch, which needs `vwall` to keep its own copy of each converted file; (3) menu bar app that starts at login; (4) battery and heat handling, then the feature roadmap.

### Status of steps 1 to 3 (2026-12-03, macOS 27.2 `26B118`, two monitors)

- **Observed:** two different test videos looped on the two monitors at window layer `-2147483622`; choices were saved by display UUID.
- **Observed (copy of the catalog, `VWALL_ROOT`):** add, remove and restore after the entry and video file were lost.
- **Observed:** the packaged app launched, and its video gallery window rendered with both monitors and sample videos, in light and dark.
- **Observed (copy of the catalog, gallery actions called from code):** set and cleared a monitor, added a lock screen video whose name was already taken (listed as "dusk 2"), and removed it after confirming.
- **Not tested:** the real catalog and lock screen with this code, choosing files and pressing buttons by clicking, Start at login, restart, monitor reconnect, and a real catalog refresh.

### Step 4: battery and heat (issue #6, 2026-12-03)

Desktop videos pause while the Mac runs on battery (`IOPSGetProvidingPowerSourceType`, change notice `kIOPSNotifyPowerSource`) and while `ProcessInfo.thermalState` is `.serious` or `.critical`. Each is a separate pause reason in the player and a setting that is on by default. A paused `AVPlayerLayer` keeps showing its last frame.

- **Observed:** on the power adapter at nominal thermal state the app read `battery=false thermal=0` and kept playing.
- **Observed (battery simulated in a test build):** playback paused and the popover said "Paused on battery power".
- **Not tested:** unplugging the power adapter, real thermal pressure, and the lock screen video (macOS plays it, so these settings do not affect it).
- **Not done:** lower frame rate instead of pausing (needs the render pipeline decision, #3).

### Window geometry and hidden monitors (issues #5 and #6, 2026-12-03)

`WindowGeometry` reads `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements])` once a second, keeping only bounds, layer, owner and alpha (titles need Screen Recording permission; bounds do not). A display counts as covered when opaque layer-0 windows of other apps hide every point of `CGDisplayBounds`. The monitor's video then pauses, while the setting is on and a desktop has a video.

- **Observed (no Screen Recording permission):** bounds and owners were returned for all 8 on-screen windows; one read took about 10 ms.
- **Observed:** a full-screen browser window (2560 x 1440 at 0,0, the whole main display including the menu bar area) made the main monitor covered; its video paused and the popover said so. A zoomed window below the menu bar does not count (unit test).
- **Not tested:** resuming when leaving full screen, Space switches, and Stage Manager.

### Overlay windows (issue #2, 2026-12-03)

`OverlayWindows` makes one borderless, non-activating `NSPanel` per monitor: transparent, no shadow, `ignoresMouseEvents`, `hidesOnDeactivate = false`, collection behavior `canJoinAllSpaces, fullScreenAuxiliary, stationary, ignoresCycle`. Windows exist only between `show()` and `hide()` and follow monitor changes. Owners draw with sublayers of each monitor's root layer.

Level decision: `.statusBar` (25), not `.screenSaver` (1000). It sits above app windows, the Dock (20) and the menu bar (24), and below menus (101), alerts and the screen saver, so an overlay never hides something the user must answer.

- **Observed (test border, two monitors):** both overlays were on screen at layer 25, in front of the menu bar and of a browser window covering the whole main display.
- **Not tested:** a macOS full-screen Space (the browser window was on the regular desktop), clicks passing through, Mission Control, and energy use while animating. No feature draws on it yet.

### Panorama across monitors (issue #7, 2026-12-03)

One `AVQueuePlayer` + `AVPlayerLooper` drives an `AVPlayerLayer` in each monitor's desktop window, so the slices share one clock and the video is decoded once. Each layer is the size of the union of all monitor frames (points, AppKit coordinates), offset by its monitor's origin, with `resizeAspectFill`; the window clips it to its monitor. The arrangement has no physical gaps, so none are added, and monitors of different density get the same slice per point. While set, the panorama replaces the per-monitor videos, which are kept for switching back. It pauses only when every monitor is hidden.

- **Observed (wide test video, two monitors, 4480 x 1440 point union):** one window per monitor at the desktop level; the gallery preview, drawn with the same math, showed a diagonal line continuing from one monitor to the next.
- **Not tested by eye:** the seam on the real desktops, monitors with different scale factors, a vertical arrangement, and per-scene crop hints (they need the scene format, #4).

**Chosen monitors and fit (same day).** `panoramaDisplays` in `settings.json` lists the spanned monitors (absent means all); the others play their own videos. The layers are laid out over the union of the spanned monitors only. `Panorama.fit` compares the video's aspect ratio (track `naturalSize` with `preferredTransform`) with that union: the share of the picture that shows, whether the top and bottom or the sides are cut, and how many monitors wide the video is (its aspect over the average monitor's). At 90% or more it counts as a fit. `Panorama.bestSpan` tries every left-to-right run of 2+ monitors and picks the one that shows the most, preferring more monitors within 2 points; spanning starts there and the gallery offers it when the current choice is worse.

- **Observed (4480 x 1440 test video, 2560 x 1440 + 1920 x 1080 monitors):** across both, 100% shows; across the left one only, 43% is cut off at the sides and the gallery offers "Left + Right". Spanning the left only, the right monitor kept `b.mp4`. Setting a video on the right kept the span; on the last spanned monitor it ended it.

### Scene format (issue #4, 2026-12-03)

The format is specified in [`docs/scene-format.md`](./scene-format.md). A desktop entry in `settings.json` may now be a `.wallpaperscene` folder instead of a video; `WallpaperScene.Playback.of` turns either into the file, loop range and focus to play. The loop uses `AVPlayerLooper(player:templateItem:timeRange:)`. The focus point is placed with `Panorama.fillFrame`: the layer gets the video's own shape (`.resize`, so no second crop) and is moved so the point is as near the middle as the edges allow; for a span the point is placed in the union and each window shows its part. The video size is loaded only when a focus is set.

- **Observed:** `vwall scene new` on the 4480 x 1440 test video with `--loop 0.5-3 --focus 0.3,0.5` wrote a valid scene; on the 2560 x 1440 monitor its layer was placed at x = -64 (centred focus would be -960). A loop ending past a 3 s video was refused with the reason and left no folder. A `format: 2` file was refused. The gallery showed scene folders with thumbnails and the "On Left" line.
- **Not checked:** that playback stays inside the loop range by eye, a scene added through the open panel in the packaged app, and scenes with several variants (only `any` plays until #10).

### Studio (issue #9, 2026-12-03)

How the pipeline works is in [`docs/scene-format.md`](./scene-format.md#studio-issue-9).

- **Seam check:** `vwall scene make` on the 48 s test clip (a 3 s test pattern repeated, with a frame counter) with `--trim 4-24 --crossfade 2` gave an 18 s loop of 540 frames. Its first frame shows pattern frame 0 (source 6.000 s) and its last frame 89 (source 5.967 s): neighbours in the source, so the loop continues without a jump. HEVC `hvc1`, 960 x 540 with `--height 540`, 30 fps.
- **Lock copy:** the same run with `--lock` wrote a 3840 x 2160 60 fps HEVC `lock.mov` that `SceneMedia.check` accepted (padded to about an hour). The whole run took about 20 s on this Mac.
- **In the app (test catalog):** "New Scene…" → Make Scene with the defaults made `scenes/long.wallpaperscene`, added and selected it. Through the store with a lock copy, the copy was registered in the catalog without converting again and the card read "Lock screen".
- **Not checked:** the studio's preview by eye (video layers do not show in window snapshots), dragging the focus point and sliders by hand, the lock copy on the real lock screen, and clips with rotation or variable frame rate.

### Render pipeline (issue #3, 2026-12-03)

Decided and measured in [`docs/render-pipeline.md`](./render-pipeline.md). In short: `AVPlayerLayer` added about 8 points of CPU across our process, the decoder and WindowServer for 4K60 HEVC and almost no GPU. A Metal shader on the decoder's 4:2:0 frames added about 14 with effects; Core Image added 23–27. Core Animation filters moved the work to a quarter of the GPU. So effects use Metal and only while on. `AVPlayerLooper` makes its item copies only after the file loads (`loopingPlayerItems` was empty right after `init`), so video outputs are attached to each copy when it first plays.

### Evening lighting (issue #11, 2026-12-03)

`SceneClock` (in `WallpaperCore`) turns the user's evening start, bedtime and wake times into `VideoEffects` and a preferred scene variant. All times are counted from the evening start, so a bedtime after midnight needs no special case. Warmth fades in over 90 minutes, dimming and a little less saturation over the hour before bed, and both fade out over the 30 minutes after waking. From bedtime to wake is the wind-down: scenes with a `night` variant play it. A grade fainter than 0.03 counts as none, so the free `AVPlayerLayer` path comes back as soon as nothing visible is left. `AppModel` checks the clock once a minute while the feature is on; the player compares the resolved playback, not only the path, so only scenes that have the variant reopen.

- **Observed (test catalog, 21:41–21:55 local):** with bedtime set three minutes ahead, the app started in "before bed" with effects on (warmth 0.6, brightness 0.7, saturation 0.8). At bedtime the side monitor's scene changed from `day.mp4` to `night.mp4` and the panorama (a plain video) was left playing. Started near the end of the morning fade, the clock turned effects off at runtime, the windows went back to plain layers, and the app process dropped to 1.7% CPU (7.0% while graded). The schedule popover and the switch with its status line ("Dimming for bedtime at 23:00") rendered in window snapshots.
- **Not checked:** the grade by eye on the real desktop (no Screen Recording permission), the popover opened from the menu bar by hand, a whole evening in real time, sleep and wake across bedtime, and time zone or daylight-saving changes (the next minute's check should pick them up). 

**Easier to use (2026-12-04, after the user tried it).** The user found the feature hard to find, the settings too many, the effect hard to see, the jump when it turned on, and the time fields awkward. Changes: an "Evening" section in the menu bar popover; each time listed as a step saying what the videos do then (`EveningLighting.steps`), the current one marked "Now"; times picked from a half-hour menu; Gentle, Medium and Strong presets (`EveningLighting.Strength`) plus Custom, which shows Warmth and Darkness sliders; a preview switch shows the bedtime look until the user turns it off or the panel closes (a five-second preview could not be stopped and was dropped). Turning effects on or off now swaps each window's layer and keeps the player, so the video carries on instead of restarting its loop.

- **Not checked:** the new section by eye, and whether swapping the layer shows a black frame or two while the first Metal frame is drawn.

### Lock screen status in the app (2026-12-04, read only)

`LockScreenChoices` reads each connected monitor's desktop choice on every saved Space from `Index.plist` and never writes it. Monitors are numbered left to right. A gallery card carries a lock badge with the numbers of the monitors using it (filled: every Space; outlined: some). The menu bar popover lists each monitor's choice. The app refreshes when its window becomes active.

- **Observed:** on two monitors and three saved Spaces it read the same aerial as `Index.plist` for each; unit tests cover differing Spaces and fallbacks.
- **Observed bug, fixed:** with separate Spaces per monitor, each Space belongs to one monitor. Applying every saved Space to every monitor put a badge on the wrong monitor. The Space-to-monitor list now comes from `com.apple.spaces` (`SpacesDisplayConfiguration`, read only).
- **Inferred:** a listed Space with no saved entry for its monitor shows that monitor's general choice.
- **Not tested:** "Displays have separate Spaces" turned off.
- **Observed by the user:** the card badges showed in the gallery (that is how the bug above was found).
- **Not tested:** the badges by eye after that fix, the menu bar lines, and an `AllSpacesAndDisplays` desktop entry ("Show on all Spaces").
- **Where it was observed:** on `feature/evening-lighting` plus these changes. As applied to `feature/basic-app`, only the build and unit tests were run.

### Choosing the lock screen from the app (2026-12-04)

Decision: the app writes `Index.plist`, replacing "the app does not write `Index.plist`" in section 7. A video's "Lock Screen" menu lists every connected monitor; choosing one converts the video if needed, then `LockScreenEdit` sets the aerial in that monitor's `Desktop` slot on each of its own Spaces (from `com.apple.spaces`), in its general `Displays` entry and in `SystemDefault`, as System Settings does. A Space's `Default` changes only when no other monitor shares the Space. `Idle`, options, dates and other monitors are kept. It refuses while `AllSpacesAndDisplays` has a desktop choice ("Show on all Spaces"). `Index.plist` and `entries.json` are backed up first, the new file is written atomically, then `WallpaperAgent` and `WallpaperAerialsExtension` are restarted. `vwall lock <name> all | <display UUID>...` does the same.

Converted copies follow use: after a change, at launch, and when the gallery window comes to the front, `Library.removeUnused` deletes our copies that no `Configuration` anywhere in `Index.plist` names (any monitor, connected or not, any Space or slot). Only copies of files still in My Videos are offered, since those can be converted again. If `Index.plist` cannot be read, nothing is deleted.

- **Observed (copy of the real store and catalog, `VWALL_ROOT`):** setting Cat Pond on monitor 1 changed exactly its general entry and its two Spaces' entries and defaults (plus `SystemDefault`); monitor 2, the `Idle` entries and the stale entries of a disconnected monitor were unchanged, and the file stayed a binary plist. Afterwards the old monitor 1 copy was no longer named anywhere.
- **Observed (user, real store, two monitors):** after choosing a video for a monitor from the app, its lock screen showed it.
- **Not tested yet:** the agent keeping the edit after restart and over a logout, a Space that has never been saved, and "Displays have separate Spaces" turned off.

**Progress (same day).** Setting a lock screen now shows its steps: checking, converting (with the share done, from ffmpeg `-progress` against the length from `ffprobe`), looping, adding, setting. `vwall add` prints the same stages.

- **Observed (`vwall add` on a copy of the catalog, Cat Pond, 14 s):** converting 29%, 62%, 94%, then looping and adding.
- **Not checked:** the app's progress line and bar by eye.
- **Later the same day:** the line became a step tracker (dots: done, current, waiting), and the card being set shows a progress ring, then a check for 2.5 s. The user confirmed the plain steps worked; the tracker and ring are not checked by eye. Then, as converting takes almost all the time and the other steps finish at once, the track after the current dot fills with the step and the time left is shown (`TimeLeft`, from the average rate so far).

**Lock Screen view (same day).** The gallery's monitors can be shown as lock screens: each monitor draws the still of its lock screen copy (the converted thumbnail, so the same crop the lock screen plays) under a drawn clock and account, and a video can be previewed on one monitor before setting it.

**Changed 2026-12-22.** Monitors are named by place (Left, Right) everywhere instead of numbered, badges included. Clicking a video in the Lock Screen view tries it at once, and the popover's Lock screen page can set one. Checked with synthetic clicks and keys on a test catalog, not on the real lock screen.

- **Not shown:** Apple wallpapers' pictures (only their names; their stills are not in the user's catalog).
- **Not checked:** the view by eye, and how close the drawn clock is to the real lock screen.
