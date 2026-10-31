# KAMRA 01

A product store for a camera that does not exist, where not a single pixel is
an image. The camera is real-time 3D, the particles and the bokeh are points
of light, and the motion follows your finger. All of it is drawn in Dart on a
Flutter `Canvas`.

> KAMRA is a fictional brand. Concept by Zain ul abideen. Nothing here is for sale.

- **No image, video, Lottie, Rive or 3D model files in the app.** The only
  assets it loads are two open-licence fonts. The app icon and the launch
  screen are pictures (iOS needs files for those), and the app's own code
  draws them: see "Icon and splash" below.
- **No rendering packages.** Flutter SDK only.
- **9,550 triangles and 15,000 points**, transformed in Dart every frame, for
  a camera you can fit with three lenses, in three finishes.

## What is in it

| Screen | What happens |
|---|---|
| Splash | The wordmark in LCD lettering on ink. iOS shows it while the app starts, and the app's first frame draws the same thing in the same place, so there is no jump. |
| Boot | 15,000 points fly in, land on the splash's letters, burst, and re-form as the camera, which turns solid. Tap to skip. |
| Home | Six cards in a pager: the camera, the lens opened up, the point cloud, a live viewfinder, the lens line-up and the camera as a wireframe. The text slides at different speeds (parallax), and arrives as each card comes to rest: the label types itself out and the headline rises a line at a time, in step with your finger. |
| Menu | An index of every section. The rows arrive one after another: each title rises, its line types itself out and the rule under it is drawn across. |
| Product page | Drag to spin the camera, with weight and a click every 30°. Tap the hotspots (they ping, one after another). Switch between SOLID, X-RAY and WIRE. Choose a finish (Silver, Graphite, Paper) and a lens (28, 35, 90): the lens unscrews, the camera turns round, the new one screws on, and the price rolls over to its new figure like an odometer. Scroll on and the lens comes apart under your finger. Further down, turn the aperture ring and slide the focus ruler to make bokeh. Specs count up. Add to bag. |
| Shop | The three lenses and four accessories, each turning live in its tile. The tiles cascade in, and rise into view as you scroll. |
| Item page | Turn a lens or an accessory with your finger, read about it, add it to the bag, or put a lens straight onto the camera. |
| Shoot | The camera, switched on: a street at night to aim at. Aperture, shutter and ISO change the depth of field, the motion blur and the grain; tap a light to focus on it; press the shutter. |
| Roll | Every frame you took, as a contact sheet. Open one and it develops from a negative. |
| How it is made | Scroll, and the camera goes from bare vertices to triangles, to hidden faces dropped, to draw order, to light. |
| Bag | Each item with its finish and lens, quantities, the total, and the notice above. The quantities and the total roll as they change. No checkout. |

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

**Three lenses, three finishes** (`lib/engine/camera_model.dart`,
`finishes.dart`). The 28, 35 and 90 share the mount, the rings and the
glass, and differ in length, so all three obey the same draw-order rules (the
depth-buffer test covers each one). A finish is a list of part colours that
the renderer blends between; nothing is rebuilt. To swap a lens, the
renderer slides the lens parts out along the axis and turns them; the camera
then turns its back to you, and the lens is exchanged while the body hides
it.

**Wireframe** (`lib/engine/wireframe.dart`). Edges are found once, with the
triangle on each side. Each frame keeps the edges of faces that look at you,
from the screen positions the renderer has already worked out, and draws
them with one `drawRawPoints(PointMode.lines)` call per colour.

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

**Scroll-scrubbed sections** (`lib/motion/sliver_scrub.dart`). A custom
`RenderSliver` holds its child still, filling the screen, while you scroll a
set distance, and reports how far through it you are. It reads that straight
from the scroll offset during layout, so what it drives follows your finger
exactly in both directions. The exploded lens and the how-it-is-made screen
both use it.

**Parallax with no rebuilds** (`lib/motion/parallax_flow.dart`). The Home
text is positioned by a `FlowDelegate` that repaints from the pager position.
Swiping moves the text, the pictures, the counter and the progress line
without rebuilding a single widget, and a test checks that.

**Words that arrive** (`lib/motion/reveal.dart`). Headlines rise into
place a line at a time, each line through its own slot. Labels type
themselves out, a few random characters racing ahead and locking onto the
real letters. Prices and quantities roll to a new value column by column,
like an odometer. Blocks rise and fade in the first time they scroll into
view, and buttons sink under a finger and spring back. Each effect is a
render object that only repaints. The real `Text` stays in the tree, laid
out where it will end up, so screen readers, hit testing and the tests see
the final words from the first frame. On Home the same effects are driven
by the pager rather than a clock, so the words follow your finger in both
directions and swiping still rebuilds nothing. With reduced motion,
everything is simply there.

**Weight and detents** (`lib/motion/inertia.dart`). The camera, the lenses
and the accessories follow the finger exactly, then coast with friction
after a fling and settle into the nearest 30° detent. Each detent fires a
haptic tick, rate-limited so a fast spin does not buzz.

**Bokeh** (`lib/features/focus_field/focus_scene.dart`). A night scene of
5,910 points of light at eight distances. Each distance gets one blur radius
from the thin-lens rule, `|1/distance − 1/focus| / f-number`, and is drawn as
one `drawRawPoints` call with that radius, so the points become discs. A disc
with four times the area gets a quarter of the light. When discs would get too
faint to see, fewer of them are drawn instead, so the total light stays the
same.

**Shoot** (`lib/features/shoot/street_scene.dart`). A street of 2,816 lights
at 24 distances (lamps, windows, shop fronts, reflections in the wet road,
two signs written in LCD segments, a string of lights by the lens) and cars
crossing. Each light becomes a disc whose size follows the circle of
confusion for the lens's focal length, the aperture and the focus distance.
A moving light is drawn as a streak as long as the distance it travels while
the shutter is open. Aperture, shutter and ISO against the brightness of the
street decide the exposure; ISO also adds grain. A photo is stored as the
ten numbers it was taken with, and the roll draws every frame again from
them, so the roll holds no pictures at all.

**Accessories** (`lib/engine/accessories.dart`). Generated like the camera:
a hood, a flash, a thumb grip and a soft release, each a few convex parts
stacked along one axis, which gives them an exact draw order too.

**How it is made** (`lib/features/how/`). The real renderer, asked for less:
its projected vertices as dots, its edges as lines with and without culling,
its parts coloured by their place in the draw order with the lighting turned
off, and finally lit.

**One camera, handed between screens** (`lib/engine/engine.dart`). The
camera's pose, finish and lens are shared. When you tap Explore, the product
page takes over drawing it and moves it from its place on the card to its
place on the page, so it keeps its angle the whole way.

**Icon and splash** (`test/tools/brand_assets_test.dart`). The icon is the
lens, drawn by the app's own renderer; the launch screen is the wordmark,
drawn by the app's own LCD code, at exactly the size and place the boot
draws it. A tool test renders both and writes them into the iOS and Android
folders.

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

# Draw the app icon and the launch screen into the platform folders
# (or KAMRA_BRAND_DIR=/some/folder to look at them first)
KAMRA_BRAND=1 flutter test test/tools/brand_assets_test.dart
```

`lib/debug/launch_flags.dart` lists `--dart-define` switches that open the
app on a given screen or state, for screenshots: a Home card, a finish, a
lens, a view, the shop, Shoot, a roll of frames, and more.

`RECORDING.md` lists the best moments to film. `TECH_NOTES.md` has the
measured numbers and what has not been checked yet.

## Licence

Code: MIT, see `LICENSE`. Fonts: Instrument Serif and JetBrains Mono, both
under the SIL Open Font License (licences in `assets/fonts/`).
