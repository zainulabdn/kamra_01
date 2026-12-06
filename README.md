<p align="center">
  <img src="docs/media/banner.png" alt="KAMRA 01, a Flutter UI concept: a camera store where not a single pixel is an image" width="100%">
</p>

<h1 align="center">KAMRA 01</h1>

<p align="center">
  <b>A Flutter UI concept: a camera store where not a single pixel is an image.</b><br>
  Real-time 3D, scroll-driven animation and kinetic type, all drawn in Dart on a Flutter <code>Canvas</code>.
</p>

<p align="center">
  <a href="https://flutter.dev"><img alt="Flutter 3.47" src="https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white"></a>
  <a href="https://dart.dev"><img alt="Dart 3.13" src="https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white"></a>
  <img alt="Platform: iOS" src="https://img.shields.io/badge/platform-iOS-111111?logo=apple&logoColor=white">
  <img alt="Image assets: 0" src="https://img.shields.io/badge/image%20assets-0-FFB000?labelColor=0A0A0B">
  <img alt="Dependencies: Flutter SDK only" src="https://img.shields.io/badge/dependencies-Flutter%20SDK%20only-FFB000?labelColor=0A0A0B">
  <img alt="224 tests" src="https://img.shields.io/badge/tests-224-2EA44F">
  <a href="LICENSE"><img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-lightgrey"></a>
</p>

<p align="center">
  <a href="#see-it-move">See it move</a> ·
  <a href="#screens">Screens</a> ·
  <a href="#whats-inside">What's inside</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#run-it">Run it</a> ·
  <a href="TECH_NOTES.md">Tech notes</a>
</p>

<br>

A product store for a camera that does not exist. The camera is real-time 3D
that you turn with a finger, its lens comes apart as you scroll, the bokeh is
thousands of points of light, and every headline arrives a line at a time.
None of it is a picture. All of it is drawn in Dart, every frame.

- **No image, video, Lottie, Rive or 3D model files in the app.** The only
  assets it loads are two open-licence fonts.
- **No rendering packages.** Flutter SDK only.
- **9,550 triangles and 15,000 points**, transformed in Dart every frame. The
  solid camera reaches the GPU in a single `drawVertices` call.

> KAMRA is a fictional brand. Concept by Zain ul abideen. Nothing here is for sale.

## See it move

<table>
  <tr>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-home.gif" width="240" alt="Boot: points fly onto the KAMRA wordmark, burst and become the camera; then the Home cards are swiped">
      <br><b>Boot and Home</b>
      <br><sub>15,000 points become the camera. Swipe the cards and the words follow your finger.</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-spin.gif" width="240" alt="The product page: the camera is dragged, flung and switched to X-ray and wireframe">
      <br><b>Turn it over</b>
      <br><sub>Drag with weight and 30° detents, then X-ray and wireframe, live.</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-configure.gif" width="240" alt="Choosing the Paper finish and the 90 mm lens, then Graphite and the 28 mm">
      <br><b>Finish and lens</b>
      <br><sub>The lens unscrews, the new one screws on, the price rolls over.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-exploded.gif" width="240" alt="Scrolling the product page: the lens comes apart group by group, with a caption for each">
      <br><b>Scroll it apart</b>
      <br><sub>The camera pins and the lens comes apart under your finger.</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-focus.gif" width="240" alt="The focus playground: the aperture ring turns and the focus ruler slides, the lights blur into discs">
      <br><b>Play with the light</b>
      <br><sub>Turn the aperture ring, slide the focus: 5,910 points of light become bokeh.</sub>
    </td>
    <td align="center" valign="top" width="33%">
      <img src="docs/media/demo-shop.gif" width="240" alt="The shop grid, a lens page, add to bag, and the bag total rolling">
      <br><b>Shop and bag</b>
      <br><sub>Every tile turns live. Spin a lens, add it, and the total rolls.</sub>
    </td>
  </tr>
</table>

<!-- Demo video: edit this file on GitHub and drag the MP4 onto this line for an inline player. -->

## Screens

<table>
  <tr>
    <td align="center" valign="top"><img src="docs/media/screens/home.png" width="176" alt="Home: the camera above the headline Light, held still"><br><sub><b>Home</b><br>Six live cards</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/product.png" width="176" alt="The product page with hotspots on the camera"><br><sub><b>Product</b><br>360° with hotspots</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/configure.png" width="176" alt="The camera in the Paper finish with the 90 mm lens, and the choices below it"><br><sub><b>Configure</b><br>3 finishes, 3 lenses</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/shop.png" width="176" alt="The shop: a grid of tiles, each with a camera or lens turning"><br><sub><b>Shop</b><br>Eight items, all 3D</sub></td>
  </tr>
  <tr>
    <td align="center" valign="top"><img src="docs/media/screens/exploded.png" width="176" alt="The exploded lens: the rear group caption under the parted lens"><br><sub><b>Exploded lens</b><br>Scroll to take it apart</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/bokeh.png" width="176" alt="The focus playground at f/1.4 with large bokeh discs"><br><sub><b>Focus playground</b><br>Thin-lens bokeh</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/wireframe.png" width="176" alt="The camera as a wireframe"><br><sub><b>Wireframe</b><br>15,266 edges, one draw call</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/xray.png" width="176" alt="The camera as a cloud of points"><br><sub><b>X-ray</b><br>15,000 points</sub></td>
  </tr>
  <tr>
    <td align="center" valign="top"><img src="docs/media/screens/shoot.png" width="176" alt="Shoot: a night street in the viewfinder, with aperture, shutter and ISO dials"><br><sub><b>Shoot</b><br>A night street to expose</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/roll.png" width="176" alt="A developed frame from the roll"><br><sub><b>Roll</b><br>Each frame is ten numbers</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/menu.png" width="176" alt="The menu: Camera, Lenses and more, Shoot, Roll, How it is made"><br><sub><b>Menu</b><br>Rows that arrive in turn</sub></td>
    <td align="center" valign="top"><img src="docs/media/screens/bag.png" width="176" alt="The bag sheet with a camera, a flash and a lens hood"><br><sub><b>Bag</b><br>Totals that roll</sub></td>
  </tr>
</table>

## What's inside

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

The how-it-is-made screen shows the pipeline on the real renderer, one pass
at a time:

<p align="center">
  <img src="docs/media/pipeline.png" alt="The camera five times: vertices, triangles, hidden faces dropped, draw order in blue to amber, and lit" width="100%">
</p>

### Rendering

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
using the screen positions the renderer has already worked out, and turns
each kept edge into a thin quad. All of them go to the GPU in one
`drawVertices` call, from buffers that never change size.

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

**Accessories** (`lib/engine/accessories.dart`). Generated like the camera:
a hood, a flash, a thumb grip and a soft release, each a few convex parts
stacked along one axis, which gives them an exact draw order too.

### Motion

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

**One camera, handed between screens** (`lib/engine/engine.dart`). The
camera's pose, finish and lens are shared. When you tap Explore, the product
page takes over drawing it and moves it from its place on the card to its
place on the page, so it keeps its angle the whole way.

### Light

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

### Drawn by the app itself

**How it is made** (`lib/features/how/`). The real renderer, asked for less:
its projected vertices as dots, its edges as lines with and without culling,
its parts coloured by their place in the draw order with the lighting turned
off, and finally lit.

**Icon and splash** (`test/tools/brand_assets_test.dart`). The icon is the
lens, drawn by the app's own renderer; the launch screen is the wordmark,
drawn by the app's own LCD code, at exactly the size and place the boot
draws it. A tool test renders both and writes them into the iOS and Android
folders.

## By the numbers

| | |
|---|---|
| Triangles in the camera | **9,550**, with any of the three lenses |
| Points in the point cloud | **15,000** |
| Points of light in the focus playground | **5,910**, at 8 distances |
| Lights in the Shoot street | **2,816**, plus 12 moving |
| Edges in the wireframe | **15,266** |
| Draw calls for the solid camera | **1** per frame |
| Image, video, Lottie, Rive or 3D files in the app | **0** |
| Rendering or state packages | **0** |
| Lines of Dart | 15,390 in `lib/`, 6,605 in tests |
| Unit and widget tests | **224**, plus on-device integration tests |

Frame times for every scene, and what has not been measured yet, are in
[`TECH_NOTES.md`](TECH_NOTES.md).

## Run it

You need Flutter 3.47 (Dart 3.13) and, for iOS, Xcode.

```sh
git clone https://github.com/zainulabdn/kamra_01.git
cd kamra_01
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

## Project structure

```text
lib/
├── app/            tokens (colour, type, spacing), theme, pills, LCD text, the shared scope
├── engine/         the 3D renderer: meshes, generators, camera, lenses, finishes,
│                   accessories, wireframe, point cloud, LCD segments
├── motion/         inertia and detents, haptics, parallax, scroll scrubbing, reveals
├── store/          catalogue and prices, bag, roll of frames, shot settings
├── debug/          the performance overlay and the screenshot launch flags
└── features/
    ├── boot/          splash and the particle boot
    ├── home/          six cards in a pager
    ├── menu/          the index
    ├── product/       product page, hotspots, configurator, lens swap, exploded view, specs
    ├── focus_field/   aperture ring, focus ruler, bokeh
    ├── shop/          shop grid and item pages
    ├── bag/           the bag sheet
    ├── shoot/         the night street and the exposure dials
    ├── roll/          contact sheet and photo view
    └── how/           how it is made
```

[`RECORDING.md`](RECORDING.md) lists the best moments to film, and
[`TECH_NOTES.md`](TECH_NOTES.md) has the measured numbers. The pictures in
`docs/media/` are screenshots and screen recordings for this page; the app
itself does not use them.

## Licence

Code: MIT, see [`LICENSE`](LICENSE). Fonts: Instrument Serif and JetBrains
Mono, both under the SIL Open Font License (licences in `assets/fonts/`).

<p align="center"><sub>If you enjoyed this, a ⭐ helps other people find it.</sub></p>
