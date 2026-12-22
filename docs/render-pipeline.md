# Render Pipeline Decision (issue #3)

**Decision (2026-12-03):** desktop videos keep playing through `AVPlayerLayer`. While a per-frame effect is on, that window switches to **`AVPlayerItemVideoOutput` (the decoder's own 4:2:0 frames) → one custom Metal shader → `CAMetalLayer`**, which is option 3 in the issue. Core Image and Core Animation filters are not used for effects.

Code: `FrameRenderer` and `VideoEffects` (WallpaperCore), `EffectSource` / `EffectLayer` and `Player.effects` (app). The spike tool is `render-bench` (`Sources/RenderBench`) with `scripts/render-bench/measure.py`; raw results are in `docs/data/render-bench-round{1,2}.json`.

## How it was measured

- **Mac:** M4 Pro on the power adapter, macOS 27.2. The video was on the 2560 x 1440 main monitor (144 Hz). The installed app was quit so its videos did not share the decoder.
- **Video:** 3840 x 2160, 60 fps HEVC at 40 Mbit/s: a moving test pattern with grain.
- **Window:** `render-bench` plays it full screen at the desktop level with aspect fill, as the app does.
- **Effect:** the same look in every pipeline that has effects: less saturation and a small blur. The Metal shader also adds a warm tint and a ripple.
- **Per mode:** 8 s of warm-up, then 25 one-second samples of `top` (%CPU and energy impact of `render-bench`, `VTDecoderXPCService` and `WindowServer`) and of the GPU driver's "Device Utilization %" (`ioreg`, IOAccelerator). No admin rights are needed.
- **Repeats:** two rounds in opposite orders agreed within about a point.

WindowServer stayed near 59% CPU even with no video, because of the other apps on screen. The "added" column subtracts that idle level, so its noise (a few points) is in it.

| Pipeline | Ours CPU | Decoder CPU | GPU util | GPU ms/frame | Added CPU (all three) |
|---|---|---|---|---|---|
| Idle (no video) | – | 1.6% | 0.5% | – | 0 |
| **`AVPlayerLayer`** (today) | 2.8% | 6.0% | ~0% | – | **+8** |
| `AVPlayerLayer` + CA filters (saturation, blur) | 2.9% | 6.2% | 24% | – | +4 |
| Core Image → Metal, no effect | 18% | 9.6% | 5% | 0.53 | +27 |
| Core Image → Metal, saturation + blur | 26% | 6.5% | 36% | 4.15 | +23 |
| Metal shader, BGRA frames | 8.7% | 10.3% | 13% | 0.78 | +18 |
| **Metal shader, 4:2:0 frames** | 8.3% | 6.6% | 20% | 0.97 | **+14** |
| Metal shader, 4:2:0, capped at ~30 fps | 6.4% | 6.7% | 15% | 0.97 | +11 |

Every pipeline that draws its own frames kept 59.6–59.9 fps (the video's rate). The capped run drew 33 fps, the step the 144 Hz display link chose for "30".

## Why

- **`AVPlayerLayer` stays the default.** It is the cheapest by far and uses almost no GPU: the system composites the decoded frames directly. So effects must be off by default and must cost nothing when off. `Player` creates no Metal objects, video outputs or display links until an effect is on.
- **Not Core Animation filters.** CPU looks low because the work moves into WindowServer's GPU work (24% for a 3-pixel blur at 1440p). The look is also limited to the built-in filters: no ripple, depth shift, particles or anything that reads the cursor.
- **Not Core Image.** It costs 2–3 times the CPU of the Metal shader in our own process, even with no effect, and 4 ms of GPU time per frame for one blur. Each new effect stacks more passes.
- **Metal, reading 4:2:0.** One pass does the colour conversion and every effect, at under 1 ms of GPU time per 1440p frame. Asking `AVPlayerItemVideoOutput` for BGRA instead made the decoder process work about 4 points harder for the conversion; reading the luma and chroma planes directly avoids that.

## For other issues

- **#6, lower frame rate:** a render-side cap is not a saving. Capped at ~30 fps the Metal path still costs more than plain `AVPlayerLayer` at 60, because the decoder still decodes every frame. A lower frame rate has to come from the video itself: the studio (#9) can encode a 30 fps version for battery use. The display link's `preferredFrameRateRange` is the way to cap drawing when an effect needs it.
- **Effects to come** (#13 parallax, #14 dev weather) add uniforms or passes to `FrameRenderer`'s shader and set `Player.effects`. Changing effects only redraws; turning them on or off rebuilds the windows.
- **Known limits of the effect path:** non-square pixels are drawn as stored, and every video is converted as BT.709 video range (the layer is tagged so, for colour matching). HDR is not handled. Quarter turns and mirrors (`preferredTransform`, as phones record) are applied in the shader (`VideoOrientation`). The plain path has none of these limits.

## In the app

Evening lighting (#11) and window-aware wallpaper (#12) use `FrameRenderer`; `VWALL_EFFECTS="saturation=0.3,warmth=0.6,blur=6"` still replaces the global `VideoEffects` look for development. Window-aware effects add per-display `WindowEffect` parameters (`focusRect`, `focusGlow`, `style`, `revealRect`, `zoom`, `zoomAnchor`) and a 17-tap staggered dual-ring circular blur kernel inside the same single-pass fragment shader, automatically disabling on battery or serious thermal pressure (and stopping window polling while locked, sleeping, or paused). Checked with the test catalog (one monitor spanning `wide.mp4`, the other playing `b.mp4`, 720p clips) for #11:

- **Effects off:** 3.1% CPU for the app process, and no renderer was created.
- **Effects on:** 8.8–9.0% CPU. Frames drawn offscreen through each window's own `EffectLayer` rectangle and the same encode call showed the span and the single monitor cropped as before, desaturated, warm and blurred.
- **Hidden monitor:** an effect source stops drawing while its monitor is hidden, like the plain path.

For #12, unit tests and offscreen Metal pixel tests in `FrameRendererTests` verified backdrop outer dim/blur + focus glow, halo inside-focus dim/feathering and 17-tap blur vs. sharp outside pixels, uncovered reveal lift suppressed under focus, and anchored zoom.

Interactive desktop clicks (#17) share this same single-pass `FrameRenderer` shader via a second constant buffer (`InteractiveParams`, `buffer(1)`, up to 6 simultaneous impulses per display) for **Ripple**, **Bloom**, and **Sparks**, or host a transparent Retina `CompanionStage` window (`desktopWindow + 2`, keeping plain `AVPlayerLayer` underneath when no other Metal effect is active) for **Spirit Fox**, **Koi Pond**, **Jellyfish**, **Butterflies**, and **Sky Dragon** — seeded deterministically per display UUID & monitor slot (`CompanionSeed`) so each monitor displays distinct color palettes, species/breeds, and autonomous movement patterns — auto-disabling on battery power or serious thermal pressure (and stopping the global mouse monitor when paused or sleeping). Unit tests and Metal GPU pixel tests in `FrameRendererTests`, `InteractiveWallpaperTests`, `CompanionStateTests`, and `NewCompanionsTests` verify simulation state transitions, per-monitor divergence, coordinate conversion, click hit-testing, and GPU output.

**Not checked:** the effect windows by eye on the real desktop (screen capture needs Screen Recording permission), effects across a span of two monitors, live multi-display window-aware transitions by eye, and energy use over hours.
