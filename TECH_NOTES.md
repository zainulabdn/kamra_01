# KAMRA 01 · technical notes

The first build was measured on 5 December 2026 and the additions (shop,
lenses, finishes, wireframe, Shoot, roll, how-it-is-made, splash, icon) on 6
December 2026. The section at the end lists what has **not** been measured or
checked yet.

## Setup

| | |
|---|---|
| Flutter | 3.47.0 stable, Dart 3.13.0 |
| Machine | MacBook Pro (M1 Pro, 16 GB) |
| Device | iPhone 17 simulator, iOS 26.2 (402 × 874 points at 3×) |
| Build mode | **Debug.** The iOS simulator cannot run profile or release builds. |
| Renderer | Impeller on Metal (from the app's own startup log) |

## Numbers you can quote

| What | Value |
|---|---|
| Triangles in the camera | **9,550** (8,960 vertices, 34 parts), with any of the three lenses |
| Triangles drawn per frame | About 4,700 after hidden faces are dropped (4,734 at 28°). Varies with the angle. |
| Lenses | **3**: 28 f/2 (28.8 mm long), 35 f/1.4 (33.5 mm), 90 f/2.4 (63.7 mm). 6,418 triangles each. |
| Finishes | **3**: Silver, Graphite, Paper. A colour blend; nothing is rebuilt. |
| Accessories | **4**, generated: hood (784 triangles), flash (532), thumb grip (416), soft release (360) |
| Edges in the wireframe | **15,266**, drawn as thin quads in **1** `drawVertices` call |
| Points in the camera's point cloud | **15,000**, drawn in 7 buckets (6 brightness levels and 1 amber), so 7 `drawRawPoints` calls |
| Points of light in the focus playground | **5,910**, at 8 distances on 5 planes, with 1 `drawRawPoints` call per distance |
| Lights in the Shoot street | **2,816** still and **12** moving, at 24 distances |
| Size of a photo on the roll | **10 numbers** (the settings it was taken with); the roll stores no pictures |
| Draw calls for the solid camera | **1** `drawVertices` per frame |
| Screens | **12**: splash, boot, Home (6 cards), menu, product page, bag, shop, item page, Shoot, roll, photo view, how it is made |
| Image, video, Lottie, Rive or 3D model files used by the app | **0**. The only assets it loads are two OFL fonts. The app icon and the launch-screen wordmark are pictures in the platform folders, drawn by the app's own renderer and LCD code (`test/tools/brand_assets_test.dart`). |
| Rendering or state packages | **0**. Flutter SDK only. |
| Lines of Dart | 13,705 in `lib/` (63 files), 6,260 in tests |

## Frame times per scene (simulator, debug build)

Taken by `integration_test/perf_test.dart`, which drives each scene the way a
person would (real drags, flings and taps). The simulator draws at 60 Hz, so
the budget per frame is 16.7 ms. "Build" is the Dart side, which includes the
3D maths; "raster" is the GPU side.

| Scene | Frames | Build ms: avg / p90 / worst | Raster ms: avg / p90 / worst | Over budget |
|---|---|---|---|---|
| Boot | 155 | 2.82 / 3.77 / 84.77 | 1.25 / 1.54 / 8.75 | 3 |
| Home, camera turning | 182 | 1.92 / 3.15 / 8.68 | 1.09 / 1.44 / 3.04 | 0 |
| Home, swiping the cards | 282 | 2.04 / 2.73 / 5.82 | 2.38 / 3.63 / 5.26 | 0 |
| Glide into the product page | 65 | 0.77 / 1.34 / 2.27 | 1.53 / 2.33 / 3.23 | 0 |
| Fling and coast | 157 | 1.82 / 2.86 / 4.58 | 1.35 / 1.71 / 3.71 | 0 |
| Exploded lens, scrubbing | 278 | 1.65 / 2.77 / 10.00 | 1.29 / 2.00 / 3.72 | 0 |
| Aperture ring and focus ruler | 239 | 1.84 / 3.45 / 5.27 | 1.70 / 2.50 / 3.71 | 0 |
| Wireframe, fling and coast | 157 | 1.63 / 2.79 / 6.45 | 2.01 / 2.91 / 6.04 | 0 |
| Lens swap (28 → 90) | 125 | 2.41 / 3.52 / 31.30 | 1.20 / 1.66 / 4.16 | 2 |
| Shoot: viewfinder, dial, focus, shutter | 231 | 1.02 / 1.22 / 6.65 | 2.56 / 3.01 / 4.86 | 0 |
| How it is made, scrolling every pass | 204 | 1.83 / 3.18 / 14.32 | 1.58 / 2.57 / 4.56 | 0 |
| Shop, eight items turning while scrolling | 159 | 2.77 / 3.27 / 5.52 | 0.97 / 1.23 / 1.53 | 0 |

The slow frames (84 ms in the boot, 31 ms in the lens swap) are one-off
spikes. They are most likely debug-mode compilation the first time that code
runs, but that is not proven: check them in a profile build.

The wireframe was first drawn as lines (`drawRawPoints(PointMode.lines)`).
That cost about 8 ms of raster time per frame, and the how-it-is-made screen
dropped 9 frames when two passes of lines cross-faded. Drawing each edge as a
thin quad, all of them in one `drawVertices` call, and drawing each edge only
once across the passes, brought it down to the figures above.

**Do not quote these as the app's frame rate.** They show that every scene
keeps up with a 60 Hz display in a debug build on a fast Mac, which is
encouraging but is not a phone.

## CPU cost per frame of each moving part

From `test/tools/bench_test.dart` (Dart VM, JIT mode, on the Mac above). A
profile build on a phone will be different; this only gives the order of
magnitude.

| Work per frame | Time |
|---|---|
| Solid camera: transform, light, order, drop hidden faces | 397 µs |
| Same, lens fully exploded | 684 µs |
| Point cloud: pose 15,000 points, light them, sort into buckets | 311 µs |
| Focus playground: lay out and record 5,910 points | 48 µs |

(Measured on 5 December, before the additions.)

## What the tests prove

- **Draw order** (`test/engine/draw_order_test.dart`). It re-renders exactly
  what the renderer submits, once with a real depth buffer and once in
  submission order, and compares every pixel. Results:
  - Assembled camera: **0 wrong pixels** in 1,320 poses (a full turn every
    3°, pitch −25° to +25°) and 144 more beyond the pitch limit.
  - The 28 and the 90: **0 wrong pixels**, assembled (a full turn) and
    opened up within 60° of the lens axis.
  - A lens sliding off for a swap: **0 wrong pixels** at four stages of its
    travel, a full turn each.
  - The scrubbed exploded view in the app: **0 wrong pixels** at 401 scroll
    positions.
  - The Home lens card: **0 wrong pixels** through 30 seconds of its sway.
  - The lens coming apart, within 60° of its axis: **0 wrong pixels** in
    5,120 poses.
- **Every lens is built by the same rules**: each piece of glass sits wholly
  inside one ring, with a thin rim and clearance from every bore, and the
  parts still separate cleanly when exploded (`test/engine/camera_model_test.dart`,
  run for all three).
- **No widget rebuilds** while swiping Home, spinning the camera, scrubbing
  the exploded view, turning the aperture ring, running the Shoot viewfinder,
  or scrolling the how-it-is-made screen. This is checked with Flutter's
  rebuild hook (`debugOnRebuildDirtyWidget`).
- **Scrub is 1:1.** Equal scroll steps give equal progress steps, in the same
  frame, in both directions (`test/motion/sliver_scrub_test.dart`).
- **Hotspots stay on their points.** Each dot is checked against where the
  renderer projected that point in the same frame, to within 0.01 px.
- **The optics behave.** A light at the focus distance is sharp and blurs on
  either side; a wider aperture or a longer lens blurs more; one stop on any
  dial moves the exposure by one stop; more exposure gives a brighter frame;
  the same settings give the same frame; tapping a light focuses on its
  distance.
- **Layout** on five phone sizes from 360 × 640 to 440 × 956, using the real
  fonts. Nothing overflows, and the camera never runs into the text. Every
  new screen is checked at the smallest and largest size with a screen
  reader switched on, which also catches semantics mistakes (it found one:
  a dial at the end of its travel offered a "decrease" with nowhere to go).
- **Contrast**: every text and background colour pair is at least 4.5:1.
- **208 unit and widget tests** pass, plus **10 on-device tests** on the
  iPhone 17 simulator. The on-device tests drive the real app and read back
  the pixels the GPU drew, for example: the Paper finish turns 2,573 paper
  pixels into 28,454; WIRE draws lines, not surfaces; the lens swap finishes
  on the 90; lowering the ISO three stops dims the viewfinder from 24.4 to
  14.9 average brightness; the draw-order pass shows its blue.

## Changes from the original plan

- **Knurled rings are shading, not teeth.** Real teeth make a ring
  non-convex, and that cannot be drawn in a correct order without a depth
  buffer. Strips of alternating normals give the same look.
- **Parts are ordered by planes, not by centroid depth.** Centroid depth got
  the lens wrong against the body at many angles. Planes are exact.
- **Triangle sorting** is built and tested, but no part of the camera needs
  it.
- **The exploded view also rolls the camera**, so the lens runs along the
  screen's diagonal. A tall screen has more room that way.
- **Bokeh uses 8 depth layers rather than 8 radius buckets.** Each depth has
  a single radius, so the result is the same. It also keeps the total light
  constant by drawing fewer discs as they grow, which the plan did not ask
  for. Without it, blurred lights washed out to a white haze.
- **The point cloud has 7 buckets**: the 6 brightness buckets in the plan,
  plus 1 for the amber parts.
- **The lens card cross-fades into the product page** instead of gliding,
  because the product page has no lens-only view to glide to.
- **`integration_test` and `flutter_driver`** (both part of the Flutter SDK)
  were added as dev dependencies for the on-device and frame-time tests.

## Added after the plan (6 December)

- **Splash and icon.** The launch screen is the boot's first frame, so the
  hand-over is invisible; the boot now starts on the wordmark and its points
  land on the letters. The icon is the lens, drawn by the renderer.
- **Finishes and lenses** on the product page, with the lens swap. The
  shorter lens has flatter glass so that every piece still fits inside its
  ring; the longer one changes the framing of the exploded view.
- **WIRE**, beside SOLID and X-RAY.
- **Bag lines**: each finish and lens is its own line, beside accessories.
- **Shop and item pages**, with four generated accessories.
- **Shoot and the roll**: a street of lights, real exposure arithmetic, tap
  to focus, an iris over the frame when the shutter fires, a contact sheet,
  and frames that develop from a negative.
- **How it is made**: the renderer's own passes, with live counts.
- **Menu** and three more Home cards.

## Not measured or not checked yet

1. **Real-phone performance.** The plan asks for 60 fps on a mid-range
   Android phone and 120 fps on a ProMotion iPhone, in profile mode. Neither
   has been measured, because no physical phone was connected. To measure,
   connect an iPhone and run:
   `flutter drive --profile -d <iphone> --driver test_driver/perf_driver.dart --target integration_test/perf_test.dart`,
   then copy `build/perf_summary.json` into the table above.
2. **Android** has not been built or run. You chose iOS only for now. The
   Android launcher icon and launch background were updated with the iOS
   ones, but not looked at on a device.
3. **Haptics** were only checked through a test hook that records each call.
   The simulator cannot vibrate, so nobody has felt them (including the new
   shutter and lens-swap feedback).
4. **Reduced motion** is built and covered by widget tests (no boot, no idle
   spin, a fade instead of the glide, no coasting, no count-up, an instant
   lens change, no iris or flying frame). It has not been tried by switching
   the setting on the simulator.
5. **Allocation in paint.** The renderer, wireframe, point cloud, focus
   playground, street and LCD readouts allocate nothing per frame apart from
   one `Vertices` object per `drawVertices` call. A few small UI painters
   (progress line, rail, toggle, ruler, add-to-bag button, iris graphic,
   swatches) still create small `Rect` and `Offset` values each frame, and
   the photo view builds a colour matrix per frame while a frame develops.
6. **The side-on limit.** On the engine test bench, if the lens is fully
   exploded and seen from almost exactly side-on, a sliver of glass tint can
   be hidden for a moment. The test caps it at 30 px out of 22,500. No
   screen in the app shows that view, and the bench only opens with a
   `--dart-define` switch.
7. **The roll is not saved.** Frames live for as long as the app runs.
   Keeping them would need a file (the settings are a dozen numbers each).
8. **The dark and tinted iOS icons** were generated but not looked at on a
   home screen in dark mode.
