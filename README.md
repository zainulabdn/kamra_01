# KAMRA 01

A product store for a camera that does not exist, where not a single pixel is
an image. The camera is real-time 3D, the particles and the bokeh are points
of light, and the motion follows your finger. All of it is drawn in Dart on a
Flutter `Canvas`.

> KAMRA is a fictional brand. Concept by Zain ul abideen. Nothing here is for sale.

- **No image, video, Lottie, Rive or 3D model files in the app.** The only
  assets it loads are two open-licence fonts. (The iOS and Android folders
  still hold Flutter's default launcher icons.)
- **No rendering packages.** Flutter SDK only.
- **9,550 triangles and 15,000 points**, transformed in Dart every frame.

## What is in it

| Screen | What happens |
|---|---|
| Boot | 15,000 points fly in, spell the wordmark, burst, and re-form as the camera, which turns solid. Tap to skip. |
| Home | Three cards in a pager: the camera, the lens opened up, and the camera as a point cloud. The text slides at different speeds (parallax). |
| Product page | Drag to spin the camera, with weight and a click every 30°. Tap the hotspots. Switch to X-ray. Scroll on and the lens comes apart under your finger. Further down, turn the aperture ring and slide the focus ruler to make bokeh. Specs count up. Add to bag. |
| Bag | The item, quantity, total, and the notice above. No checkout. |

Long-press the **KAMRA** wordmark on Home to show a small overlay with
frames per second, frame time, triangles drawn and the point count.

## How it works

**Real-time 3D on a Canvas** (`lib/engine/`). Every part of the camera is
generated at startup: barrels and glass by revolving a 2D outline
(`lathe`), the body as a box with rounded edges, the iris from nine flat
blades. Each frame, every vertex is rotated, projected and lit in Dart into
typed lists that are allocated once, and the whole scene goes to the GPU in a
single `Canvas.drawVertices` call. Canvas has no depth buffer, so the draw
order does all the work: parts attached to the front, back and top of the
body are separated from it by a plane, and which side of that plane the eye
is on decides what is drawn first. Lens rings are split into an inside wall
and an outside so the glass can be drawn between them. A test re-renders the
same triangles with a real depth buffer and checks that the two agree pixel
for pixel.

**Point cloud** (`lib/engine/point_cloud.dart`). 15,000 points are scattered
over the camera's surface, more where there is more surface, from a fixed
seed so every run is the same. Each point also has a place in a random
scatter and in the wordmark. Morphing is one spring per point with its own
small delay. Points are drawn with `Canvas.drawRawPoints`: they are sorted
into seven brightness buckets each frame, one draw call per bucket, into
buffers that are allocated once.

**LCD numerals** (`lib/engine/lcd.dart`). Seven-segment digits plus seven
extra segments for letters, each segment a small polygon. Glyph paths are
built once per size and reused, with the unlit segments drawn faintly behind,
like a camera's top LCD. Numbers are written digit by digit into a fixed
buffer, so a readout that changes every frame never creates a string.

**Scroll-scrubbed exploded view** (`lib/motion/sliver_scrub.dart`). A custom
`RenderSliver` holds its child still, filling the screen, while you scroll a
further 1.7 screens, and reports how far through that distance you are. It
reads that straight from the scroll offset during layout, so the lens follows
your finger exactly in both directions, with no animation in between.

**Parallax with no rebuilds** (`lib/motion/parallax_flow.dart`). The Home
text is positioned by a `FlowDelegate` that repaints from the pager position.
Swiping moves the text, the 3D products, the counter and the progress line
without rebuilding a single widget, and a test checks that.

**Weight and detents** (`lib/motion/inertia.dart`). The camera follows the
finger exactly, then coasts with friction after a fling and settles into the
nearest 30° detent. Each detent fires a haptic tick, rate-limited so a fast
spin does not buzz.

**Bokeh** (`lib/features/focus_field/focus_scene.dart`). A night scene of
5,910 points of light at eight distances. Each distance gets one blur radius
from the thin-lens rule, `|1/distance − 1/focus| / f-number`, and is drawn as
one `drawRawPoints` call with that radius, so the points become discs. A disc
with four times the area gets a quarter of the light. When discs would get too
faint to see, fewer of them are drawn instead, so the total light stays the
same.

**One camera, handed between screens** (`lib/engine/engine.dart`). The
camera's pose is shared. When you tap Explore, the product page takes over
drawing it and moves it from its place on the card to its place on the page,
so it keeps its angle the whole way.

## Run it

```sh
flutter run                                   # the app
flutter test                                  # unit and widget tests
flutter test integration_test/engine_test.dart -d <device>   # on a device

# Frame times per scene, written to build/perf_summary.json.
# Use --profile on a real phone; simulators only run debug builds.
flutter drive --profile -d <device> \
  --driver test_driver/perf_driver.dart \
  --target integration_test/perf_test.dart
```

Developer tools:

```sh
# Render the camera, boot, Home, exploded view, focus field or LCD font to PNG
KAMRA_SHEET_DIR=/some/folder [KAMRA_SHEET=boot|home|exploded|focus|lcd] \
  flutter test test/tools/contact_sheet_test.dart

# CPU cost per frame of each moving part (desktop, JIT: order of magnitude)
KAMRA_BENCH=1 flutter test test/tools/bench_test.dart
```

`lib/debug/launch_flags.dart` lists `--dart-define` switches that open the
app on a given screen or state, for screenshots.

`RECORDING.md` lists the six best moments to film. `TECH_NOTES.md` has the
measured numbers and what has not been checked yet.

## Licence

Code: MIT, see `LICENSE`. Fonts: Instrument Serif and JetBrains Mono, both
under the SIL Open Font License (licences in `assets/fonts/`).
