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
| Lines of Dart | 15,390 in `lib/` (64 files), 6,605 in tests |

## Frame times per scene (simulator, debug build)

Taken by `integration_test/perf_test.dart`, which drives each scene the way a
person would (real drags, flings and taps). The simulator draws at 60 Hz, so
the budget per frame is 16.7 ms. "Build" is the Dart side, which includes the
3D maths; "raster" is the GPU side.

| Scene | Frames | Build ms: avg / p90 / worst | Raster ms: avg / p90 / worst | Over budget |
|---|---|---|---|---|
| Boot | 157 | 3.20 / 3.99 / 87.73 | 0.98 / 1.26 / 3.07 | 2 |
| Home, camera turning | 183 | 2.17 / 3.57 / 5.58 | 0.81 / 1.17 / 1.92 | 0 |
| Home, swiping the cards | 291 | 1.69 / 2.09 / 4.42 | 1.94 / 3.06 / 5.01 | 0 |
| Glide into the product page | 60 | 0.94 / 2.15 / 6.01 | 1.27 / 1.88 / 2.61 | 0 |
| Fling and coast | 163 | 1.61 / 2.87 / 3.62 | 1.26 / 1.80 / 2.90 | 0 |
| Exploded lens, scrubbing | 294 | 1.60 / 2.81 / 8.05 | 1.35 / 2.08 / 7.62 | 0 |
| Aperture ring and focus ruler | 313 | 0.97 / 2.30 / 4.38 | 1.39 / 2.01 / 2.71 | 0 |
| Wireframe, fling and coast | 163 | 1.82 / 4.09 / 5.01 | 1.60 / 2.85 / 6.40 | 0 |
| Lens swap (28 → 90) | 128 | 2.74 / 4.33 / 30.78 | 1.15 / 1.58 / 3.76 | 2 |
| Shoot: viewfinder, dial, focus, shutter | 236 | 1.05 / 2.03 / 6.91 | 2.45 / 3.33 / 4.21 | 0 |
| How it is made, scrolling every pass | 214 | 1.88 / 3.90 / 13.24 | 1.47 / 2.71 / 6.33 | 0 |
| Shop, eight items turning while scrolling | 157 | 2.55 / 3.25 / 3.96 | 1.19 / 1.69 / 3.80 | 0 |

The slow frames (88 ms in the boot, 31 ms in the lens swap) are one-off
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
- **Words arrive without rebuilding anything** (`test/motion/reveal_test.dart`).
  A headline is split into lines exactly where the Text breaks it, with the
  real fonts; each effect paints nothing at 0 and simply the Text at 1; a
  block waits until it is scrolled into view; a price holds its new value at
  once while the pixels roll to it. On Home the headline follows the pager
  both ways, by exactly as far as the pager has gone, and swiping still
  rebuilds no widget. With reduced motion everything is simply there.
- **Contrast**: every text and background colour pair is at least 4.5:1.
- **224 unit and widget tests** pass, plus **10 on-device tests** on the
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
- **Prices in US dollars.** The camera with its 35 is $1,890 (body $1,490;
  lenses $520, $400 and $640; accessories from $24).
- **Motion everywhere** (`lib/motion/reveal.dart`). Headlines rise a line at
  a time, labels type themselves out, prices and quantities roll like an
  odometer, blocks rise as they scroll into view, buttons give under a
  finger, the bag count pops, hotspots ping, pages rise in, and an item's
  picture lags behind as its page scrolls. All of it paints; none of it
  rebuilds. The frame times above were measured with all of it in.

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
