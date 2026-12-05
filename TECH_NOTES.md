# KAMRA 01 · technical notes

Everything here was measured on 5 December 2026 unless it says otherwise. The
section at the end lists what has **not** been measured or checked yet.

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
| Triangles in the camera | **9,550** (8,960 vertices, 34 parts) |
| Triangles drawn per frame | About 4,700 after hidden faces are dropped (4,739 in the overlay at 28°). Varies with the angle. |
| Points in the camera's point cloud | **15,000**, drawn in 7 buckets (6 brightness levels and 1 amber), so 7 `drawRawPoints` calls |
| Points of light in the focus playground | **5,910**, at 8 distances on 5 planes, with 1 `drawRawPoints` call per distance |
| Draw calls for the solid camera | **1** `drawVertices` per frame |
| Image, video, Lottie, Rive or 3D model files used by the app | **0**. The only assets it loads are two OFL fonts. The platform folders still hold Flutter's default launcher icons. |
| Rendering or state packages | **0**. Flutter SDK only. |
| Lines of Dart | 7,948 in `lib/`, 4,662 in tests |

## Frame times per scene (simulator, debug build)

Taken by `integration_test/perf_test.dart`, which drives each scene the way a
person would (real drags and flings). The simulator draws at 60 Hz, so the
budget per frame is 16.7 ms. "Build" is the Dart side, which includes the 3D
maths; "raster" is the GPU side.

| Scene | Frames | Build ms: avg / p90 / worst | Raster ms: avg / p90 / worst | Over budget |
|---|---|---|---|---|
| Boot | 154 | 2.42 / 3.55 / 84.53 | 0.97 / 1.22 / 5.66 | 1 |
| Home, camera turning | 177 | 2.39 / 5.86 / 7.82 | 0.88 / 1.26 / 3.25 | 0 |
| Home, swiping the cards | 289 | 1.90 / 2.22 / 43.44 | 2.28 / 3.80 / 5.98 | 1 |
| Glide into the product page | 62 | 0.37 / 0.53 / 1.07 | 1.63 / 3.68 / 6.84 | 0 |
| Fling and coast | 156 | 2.25 / 4.77 / 8.33 | 1.18 / 1.80 / 7.54 | 0 |
| Exploded lens, scrubbing | 284 | 1.67 / 3.90 / 10.47 | 1.32 / 2.33 / 9.04 | 0 |
| Aperture ring and focus ruler | 249 | 1.20 / 2.49 / 5.61 | 1.62 / 2.50 / 7.61 | 0 |

The two slow frames (84 ms in the boot, 43 ms while swiping) are one-off
spikes. They are most likely debug-mode compilation the first time that code
runs, but that is not proven: check them in a profile build.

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

## What the tests prove

- **Draw order** (`test/engine/draw_order_test.dart`). It re-renders exactly
  what the renderer submits, once with a real depth buffer and once in
  submission order, and compares every pixel. Results:
  - Assembled camera: **0 wrong pixels** in 1,320 poses (a full turn every
    3°, pitch −25° to +25°) and 144 more beyond the pitch limit.
  - The scrubbed exploded view in the app: **0 wrong pixels** at 401 scroll
    positions.
  - The Home lens card: **0 wrong pixels** through 30 seconds of its sway.
  - The lens coming apart, within 60° of its axis: **0 wrong pixels** in
    5,120 poses.
- **No widget rebuilds** while swiping Home, spinning the camera, scrubbing
  the exploded view, or turning the aperture ring. This is checked with
  Flutter's rebuild hook (`debugOnRebuildDirtyWidget`).
- **Scrub is 1:1.** Equal scroll steps give equal progress steps, in the same
  frame, in both directions (`test/motion/sliver_scrub_test.dart`).
- **Hotspots stay on their points.** Each dot is checked against where the
  renderer projected that point in the same frame, to within 0.01 px.
- **Layout** on five phone sizes from 360 × 640 to 440 × 956, using the real
  fonts. Nothing overflows, and the camera never runs into the text.
- **Contrast**: every text and background colour pair is at least 4.5:1.
- **131 unit and widget tests** pass, plus **7 on-device tests** on the iPhone
  17 simulator. The on-device tests drive the real app and read back the
  pixels the GPU drew.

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

## Not measured or not checked yet

1. **Real-phone performance.** The plan asks for 60 fps on a mid-range
   Android phone and 120 fps on a ProMotion iPhone, in profile mode. Neither
   has been measured, because no physical phone was connected. To measure,
   connect an iPhone and run:
   `flutter drive --profile -d <iphone> --driver test_driver/perf_driver.dart --target integration_test/perf_test.dart`,
   then copy `build/perf_summary.json` into the table above.
2. **Android** has not been built or run. You chose iOS only for now.
3. **Haptics** were only checked through a test hook that records each call.
   The simulator cannot vibrate, so nobody has felt them.
4. **Reduced motion** is built and covered by a widget test (no boot, no idle
   spin, a fade instead of the glide, no coasting, no count-up). It has not
   been tried by switching the setting on the simulator.
5. **Allocation in paint.** The renderer, point cloud, focus playground and
   LCD readouts allocate nothing per frame apart from the one `Vertices`
   object the plan allows. A few small UI painters (progress line, rail,
   toggle, ruler, add-to-bag button, iris graphic) still create small `Rect`
   and `Offset` values each frame.
6. **The side-on limit.** On the engine test bench, if the lens is fully
   exploded and seen from almost exactly side-on, a sliver of glass tint can
   be hidden for a moment. The test caps it at 30 px out of 22,500. No
   screen in the app shows that view, and the bench only opens with a
   `--dart-define` switch.
