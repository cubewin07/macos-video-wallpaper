# Scene Format (version 1)

A scene is a folder named `<Name>.wallpaperscene` holding `scene.json` and, usually, its media. The app declares the extension as a package type, so Finder shows the folder as one file. Issue [#4](https://github.com/cubewin07/macos-video-wallpaper/issues/4); code in `Sources/WallpaperCore/WallpaperScene.swift` and `SceneMedia.swift`.

```text
Rain.wallpaperscene/
├── scene.json
├── day.mov
├── night.mov
└── lock.mov        # optional, lock screen–ready
```

## `scene.json`

```json
{
  "format": 1,
  "id": "36D8378B-69B9-4000-9786-CBF7C61DD04B",
  "name": "Rain",
  "tags": ["calm", "night"],
  "variants": [
    { "kind": "any", "video": "day.mov", "loop": { "start": 2, "end": 30 }, "focus": { "x": 0.3, "y": 0.5 } },
    { "kind": "night", "video": "night.mov" }
  ],
  "lockScreenVideo": "lock.mov",
  "effects": { },
  "widgetTheme": { }
}
```

| Key | Required | Meaning |
|---|---|---|
| `format` | yes | Schema version. A file newer than the reader's version is refused with a reason, not half read. |
| `id` | yes | Stays the same when the scene is renamed, moved or shared. `vwall` writes a UUID. |
| `name` | yes | Shown to the user. |
| `tags` | no | Free words for finding and mixing scenes. |
| `variants` | yes, 1+ | The videos. See below. |
| `lockScreenVideo` | no | A `.mov` already in the lock screen format (silent HEVC, padded to about an hour), so "Add to Lock Screen" starts from it. |
| `effects` | no | Dev weather mapping for [#14](https://github.com/cubewin07/macos-video-wallpaper/issues/14). See [Dev weather](#dev-weather-effects). |
| `widgetTheme` | no | Widget theme for [#16](https://github.com/cubewin07/macos-video-wallpaper/issues/16). Not read yet; any JSON is kept as written. |

### Variants

| Key | Required | Meaning |
|---|---|---|
| `kind` | yes | `any`, `dawn`, `day`, `dusk`, `night` or `rain`. Another word is a warning, so a newer kind does not break an older reader. Two variants may not share a kind. |
| `video` | yes | Relative to the scene folder, or an absolute path to a file kept elsewhere. An absolute path works on this Mac only; a relative one may not leave the folder (`..`). |
| `loop` | no | `start` and `end` in seconds: the part that loops. The whole video when absent. At least half a second, and inside the video. |
| `focus` | no | The point to keep in view when a monitor's shape crops the picture: `x` and `y` from 0 (left, top) to 1 (right, bottom). The centre when absent. Applies to one monitor and to a span across monitors. |

Which variant plays, first match first:

1. During evening lighting's wind-down ([#11](https://github.com/cubewin07/macos-video-wallpaper/issues/11)), from bedtime until wake: `night`.
2. With *Day scenes* on ([#10](https://github.com/cubewin07/macos-video-wallpaper/issues/10)): `rain` while it rains (only if the user asked for that), then the one for the sun. `dawn` and `dusk` are while the sun is within 6 degrees of the horizon, and fall back to `day`.
3. `any`, or the first variant.

A change of variant fades over 2.5 seconds.

### Dev weather (`effects`)

*Follow my projects* ([#14](https://github.com/cubewin07/macos-video-wallpaper/issues/14)) has three moods: `storm` (a test, build or CI run failed), `clear` (CI passed, or a failure was fixed) and `working` (a coding agent or CI runs). A scene may change any part of them; what it leaves out keeps the built-in value:

```json
"effects": {
  "storm": { "weather": "snow", "amount": 0.8, "wind": 0.4, "saturation": 0.7, "brightness": 0.8, "warmth": -0.2 },
  "working": { "weather": "none", "warmth": 0.1 }
}
```

`weather` is `snow`, `rain`, `leaves` or `none`; `amount` 0 to 1; `wind` -1 (left) to 1; `saturation` and `brightness` are 1 when unchanged; `warmth` -1 to 1. `clear` only changes the picture. With a different scene on each monitor, one mapping applies to all of them.

## Checks

- **Manifest** (`validate`): empty id or name, no variants, duplicate kinds, unknown kinds (warning), bad loop or focus values, files missing or outside the folder, absolute paths (warning: not shareable).
- **Media** (`SceneMedia.check`): each variant must be a video macOS can play, with the loop inside its length; a `lockScreenVideo` is checked for HEVC, no sound and about an hour (warnings).

Errors stop a scene from being made or added; warnings do not.

## Making scenes

```bash
vwall scene new <video> [--name <name>] [--out <folder>] [--copy]
                [--loop <start>-<end>] [--focus <x>,<y>] [--tag <tag>]…
vwall scene add <folder.wallpaperscene> <dawn|day|dusk|night|rain|any> <video> [--copy] [--loop …] [--focus …]
vwall scene check <folder.wallpaperscene>
```

`scene new` makes a one-variant scene next to the video (or in `--out`). Without `--copy` it points at the video where it is, like the app's own videos; with `--copy` the video goes inside the folder (on APFS the copy shares the original's blocks) so the scene can be shared. It refuses, leaving nothing behind, if any check fails. `scene add` gives a scene another variant, or replaces the one of that kind, and changes nothing if a check fails. `scene check` prints every problem and exits 1 on errors.

In the app, "Add Videos…" also takes scene folders.

## Studio (issue #9)

`vwall scene make` and the app's "New Scene…" sheet run `Studio.make`, which encodes the media instead of pointing at it:

```bash
vwall scene make <video> [--name <name>] [--out <folder>] [--trim <in>-<out>]
                 [--crossfade <seconds>] [--height <pixels>] [--focus <x>,<y>] [--lock] [--tag <tag>]…
```

1. **Trim** to the in and out points (at least 1 s).
2. **Seamless loop:** the result starts `crossfade` seconds into the trimmed part and, over its last `crossfade` seconds, fades into the trimmed part's opening (ffmpeg `xfade`). Its last frame is the source frame just before its first, so the loop has no jump. The blend is at most a third of the trimmed part; 0 makes a plain cut.
3. **Encode** silent HEVC (`hvc1`), at most 60 fps, no taller than `--height` (the app uses the tallest monitor in pixels) and never scaled up. The scene's `video.mov` has no `loop` key: the file is the loop.
4. **Lock screen copy** (`--lock`): the looped video converted to the tested lock screen format (4K 16:9, cropped around the focus point, HEVC Main 10) and padded to about an hour, as `lock.mov` and `lockScreenVideo`. "Add to Lock Screen" registers it as is (`Library.addPrepared`), without converting again.
5. **Write** `scene.json` and check it, all in a hidden folder that is renamed into place only when everything passed.

The app saves studio scenes in its data folder (`scenes/`) and adds them to My Videos; removing one moves its folder to the Trash.
