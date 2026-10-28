// End-to-end check of the Phase 1 engine on a real device or simulator:
//
//   flutter test integration_test/engine_test.dart -d <device id>
//
// It launches the real app, reads back the pixels the GPU produced, and
// drives the screen with real gestures.

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kamra_01/app/wordmark.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/boot/boot_screen.dart';
import 'package:kamra_01/features/boot/boot_sequence.dart';
import 'package:kamra_01/features/debug_engine/engine_debug_screen.dart';
import 'package:kamra_01/features/focus_field/aperture_dial.dart';
import 'package:kamra_01/features/focus_field/focus_field_section.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/features/product/buy_bar.dart';
import 'package:kamra_01/features/product/product_hero.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/features/how/how_screen.dart';
import 'package:kamra_01/features/shoot/shoot_screen.dart';
import 'package:kamra_01/main.dart';

class _Stats {
  _Stats(this.width, this.height, this.pixels);
  final int width, height;
  final Uint8List pixels; // RGBA

  /// Fraction of pixels that are not the ink background.
  double get coverage {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if ((pixels[i] - 0x0A).abs() > 14 ||
          (pixels[i + 1] - 0x0A).abs() > 14 ||
          (pixels[i + 2] - 0x0B).abs() > 14) {
        n++;
      }
    }
    return n / (pixels.length / 4);
  }

  /// Pixels close to the amber accent (the accent ring and shutter button).
  int get amber {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] > 190 &&
          pixels[i + 1] > 110 &&
          pixels[i + 1] < 200 &&
          pixels[i + 2] < 70) {
        n++;
      }
    }
    return n;
  }

  /// Of the pixels that are not background, the fraction whose right-hand
  /// neighbour is not background either. A solid surface scores close to 1;
  /// a cloud of separate points scores much lower.
  double get solidity {
    bool lit(int i) =>
        (pixels[i] - 0x0A).abs() > 14 ||
        (pixels[i + 1] - 0x0A).abs() > 14 ||
        (pixels[i + 2] - 0x0B).abs() > 14;
    var n = 0, joined = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width - 1; x++) {
        final i = (y * width + x) * 4;
        if (!lit(i)) continue;
        n++;
        if (lit(i + 4)) joined++;
      }
    }
    return n == 0 ? 0 : joined / n;
  }

  /// Pixels close to the paper white of the point cloud.
  int get paper {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] > 150 && pixels[i + 1] > 145 && pixels[i + 2] > 135) n++;
    }
    return n;
  }

  /// Bounding box of the paper-white pixels: left, top, right, bottom.
  List<int> get paperBounds {
    var l = width, t = height, r = 0, b = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        if (pixels[i] > 150 && pixels[i + 1] > 145 && pixels[i + 2] > 135) {
          if (x < l) l = x;
          if (x > r) r = x;
          if (y < t) t = y;
          if (y > b) b = y;
        }
      }
    }
    return [l, t, r, b];
  }

  /// Clearly blue pixels (the first-drawn parts in the draw-order pass).
  int get blue {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i + 2] > 120 && pixels[i + 2] > pixels[i] + 40) n++;
    }
    return n;
  }

  /// Average brightness, 0 to 255.
  double get brightness {
    var sum = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      sum += pixels[i] + pixels[i + 1] + pixels[i + 2];
    }
    return sum / (pixels.length / 4) / 3;
  }

  /// Pixels close to the silver of the top plate.
  int get silver {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      final r = pixels[i], g = pixels[i + 1], b = pixels[i + 2];
      if (r > 110 && (r - g).abs() < 12 && (b - r).abs() < 16) n++;
    }
    return n;
  }

  double differenceFrom(_Stats other) {
    var n = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if ((pixels[i] - other.pixels[i]).abs() > 24 ||
          (pixels[i + 1] - other.pixels[i + 1]).abs() > 24 ||
          (pixels[i + 2] - other.pixels[i + 2]).abs() > 24) {
        n++;
      }
    }
    return n / (pixels.length / 4);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final scene = find.byKey(EngineDebugScreen.sceneKey);

  Future<_Stats> capture(WidgetTester tester, [Finder? of]) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(of ?? scene);
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      final stats = _Stats(
        image.width,
        image.height,
        data!.buffer.asUint8List(),
      );
      image.dispose();
      return stats;
    }))!;
  }

  Future<void> run(WidgetTester tester, Duration time) async {
    final end = DateTime.now().add(time);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('the camera is drawn by the GPU, turns, rotates and explodes', (
    tester,
  ) async {
    await tester.pumpWidget(
      KamraApp(
        engine: KamraEngine(wordmark: 'KAMRA'),
        skipBoot: true,
        home: const EngineDebugScreen(),
      ),
    );
    await tester.pump();
    final state = tester.state<EngineDebugScreenState>(
      find.byType(EngineDebugScreen),
    );
    await run(tester, const Duration(milliseconds: 600));

    // 1. Vertex colours reach the screen: dark body, silver plate, amber.
    final first = await capture(tester);
    debugPrint(
      'KAMRA e2e: ${first.width}x${first.height} '
      'coverage ${(first.coverage * 100).toStringAsFixed(1)}% '
      'silver ${first.silver} amber ${first.amber}',
    );
    expect(first.coverage, greaterThan(0.05));
    expect(first.coverage, lessThan(0.60));
    expect(first.silver, greaterThan(400));
    expect(first.amber, greaterThan(40));

    // 2. It turns on its own, and frames do not rebuild widgets.
    final builds = state.buildCount;
    final timings = <FrameTiming>[];
    void onTimings(List<FrameTiming> t) => timings.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(onTimings);
    final yaw = state.pose.yaw;
    await run(tester, const Duration(seconds: 3));
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    expect(state.pose.yaw, greaterThan(yaw + 1.0));
    expect(state.buildCount, builds);
    final turned = await capture(tester);
    expect(turned.differenceFrom(first), greaterThan(0.02));
    if (timings.isNotEmpty) {
      double avg(Duration Function(FrameTiming) f) =>
          timings.map((t) => f(t).inMicroseconds).reduce((a, b) => a + b) /
          timings.length /
          1000;
      debugPrint(
        'KAMRA e2e: ${timings.length} frames, '
        'build+paint ${avg((t) => t.buildDuration).toStringAsFixed(2)} ms, '
        'raster ${avg((t) => t.rasterDuration).toStringAsFixed(2)} ms '
        '(debug build: not a performance number)',
      );
    }

    // 3. A real drag rotates it.
    final before = state.pose.yaw;
    await tester.timedDrag(
      scene,
      const Offset(220, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(state.pose.yaw - before, greaterThan(1.5));

    // 4. Double-tap explodes the lens; the picture changes and it still has
    //    glass, rings and the accent in it.
    await tester.tap(scene);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(scene);
    await run(tester, const Duration(milliseconds: 1800));
    expect(state.pose.explode, greaterThan(0.98));
    final exploded = await capture(tester);
    debugPrint(
      'KAMRA e2e: exploded coverage '
      '${(exploded.coverage * 100).toStringAsFixed(1)}% '
      'amber ${exploded.amber}',
    );
    expect(exploded.coverage, greaterThan(0.03));
    expect(exploded.amber, greaterThan(10));

    await tester.tap(scene);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(scene);
    await run(tester, const Duration(milliseconds: 1800));
    expect(state.pose.explode, lessThan(0.02));
  });

  testWidgets('the boot draws the wordmark in points, then hands over; the '
      'HUD opens from the wordmark', (tester) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine));
    await tester.pump();
    expect(find.byType(BootScreen), findsOneWidget);
    final boot = tester.state<BootScreenState>(find.byType(BootScreen));

    // 1. Just before the burst the points spell the wordmark: a wide, short
    //    band of light across the middle of the screen.
    while (boot.sequence.time < BootSequence.burstAt - 0.1) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final word = await capture(tester, find.byKey(BootScreen.sceneKey));
    final box = word.paperBounds;
    debugPrint(
      'KAMRA e2e: boot at ${boot.sequence.time.toStringAsFixed(2)} s, '
      '${word.paper} lit pixels in $box of ${word.width}x${word.height}',
    );
    expect(word.paper, greaterThan(1500));
    expect((box[2] - box[0]) / word.width, inInclusiveRange(0.7, 0.92));
    expect((box[3] - box[1]) / word.height, lessThan(0.12));

    // 2. Then they form the camera: the light spreads out vertically.
    while (boot.sequence.time < BootSequence.fadeAt - 0.05) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final camera = await capture(tester, find.byKey(BootScreen.sceneKey));
    final box2 = camera.paperBounds;
    debugPrint('KAMRA e2e: point camera ${camera.paper} lit pixels in $box2');
    expect((box2[3] - box2[1]) / camera.height, greaterThan(0.14));
    expect(camera.amber, greaterThan(10), reason: 'amber accent points');

    // 3. It ends on the solid camera, on Home.
    await run(tester, const Duration(milliseconds: 900));
    expect(find.byType(BootScreen), findsNothing);
    final solid = await capture(tester, find.byKey(HomeScreen.sceneKey));
    expect(solid.silver, greaterThan(400));
    expect(solid.coverage, greaterThan(0.05));

    // 4. Long-press the wordmark: the HUD appears and counts frames.
    await run(tester, const Duration(milliseconds: 600));
    await tester.longPress(find.byType(Wordmark));
    await run(tester, const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('hud')), findsOneWidget);
    await tester.longPress(find.byType(Wordmark));
    await tester.pump();
    expect(find.byKey(const ValueKey('hud')), findsNothing);
  });

  testWidgets('Home pages between its three products and the camera glides '
      'into the product page', (tester) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 500));
    final home = find.byKey(HomeScreen.sceneKey);
    final pager = find.byKey(HomeScreen.pagerKey);
    final width = tester.getSize(pager).width;

    // Card 1: the solid camera.
    final camera = await capture(tester, home);
    expect(camera.silver, greaterThan(400));

    // Card 3: the point cloud. Hardly any silver, lots of points.
    for (var i = 0; i < 2; i++) {
      await tester.fling(pager, Offset(-width * 0.6, 0), 900);
      await run(tester, const Duration(milliseconds: 900));
    }
    final cloud = await capture(tester, home);
    debugPrint(
      'KAMRA e2e: home camera solidity '
      '${camera.solidity.toStringAsFixed(2)}, cloud card solidity '
      '${cloud.solidity.toStringAsFixed(2)}, paper ${cloud.paper}',
    );
    expect(cloud.paper, greaterThan(600));
    expect(camera.solidity, greaterThan(0.9));
    expect(cloud.solidity, lessThan(camera.solidity - 0.1));

    // Back to card 1 and open the product page.
    for (var i = 0; i < 2; i++) {
      await tester.fling(pager, Offset(width * 0.6, 0), 900);
      await run(tester, const Duration(milliseconds: 900));
    }
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    // Mid-glide: Home no longer draws the camera, the product page does,
    // and it is still between its two places.
    await run(tester, const Duration(milliseconds: 330));
    final homeMid = await capture(tester, home);
    final productMid = await capture(tester, find.byKey(ProductPage.sceneKey));
    expect(homeMid.coverage, lessThan(0.002));
    expect(productMid.silver, greaterThan(400));
    await run(tester, const Duration(milliseconds: 700));
    final product = await capture(tester, find.byKey(ProductPage.sceneKey));
    debugPrint(
      'KAMRA e2e: glide silver ${productMid.silver} -> ${product.silver} '
      '(the camera grows as it arrives)',
    );
    expect(product.silver, greaterThan(productMid.silver));

    // And back again.
    await tester.tap(find.byKey(const ValueKey('back')));
    await run(tester, const Duration(milliseconds: 1000));
    expect(find.byType(ProductPage), findsNothing);
    final again = await capture(tester, home);
    expect(again.silver, greaterThan(400));
  });

  testWidgets('on the product page the camera spins with inertia, shows '
      'hotspots, and turns into a point cloud', (tester) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await run(tester, const Duration(milliseconds: 1000));
    final scene = find.byKey(ProductPage.sceneKey);
    final spin = find.byKey(ProductHero.spinKey);

    // 1. A real fling: it keeps turning after the finger lifts, then rests
    //    on a 30 degree detent.
    final before = await capture(tester, scene);
    final yaw = engine.hero.yaw;
    await tester.timedDrag(
      spin,
      const Offset(180, 0),
      const Duration(milliseconds: 120),
    );
    final atRelease = engine.hero.yaw;
    await run(tester, const Duration(milliseconds: 2500));
    expect(atRelease - yaw, greaterThan(1.0));
    expect(engine.hero.yaw - atRelease, greaterThan(0.5), reason: 'coasted');
    final detents = engine.hero.yaw / (3.141592653589793 / 6);
    expect(detents, closeTo(detents.roundToDouble(), 1e-3));
    final after = await capture(tester, scene);
    expect(after.differenceFrom(before), greaterThan(0.02));
    debugPrint(
      'KAMRA e2e: fling turned ${(atRelease - yaw).toStringAsFixed(2)} rad '
      'under the finger and ${(engine.hero.yaw - atRelease).toStringAsFixed(2)}'
      ' rad coasting, resting at ${(detents * 30).round()} degrees',
    );

    // 2. A hotspot label opens under its dot.
    engine.hero
      ..yaw = 0.4
      ..pitch = 0.2
      ..markChanged();
    await run(tester, const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('hotspot-2')));
    await run(tester, const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('hotspot-label-2')).hitTestable(),
      findsNothing,
      reason: 'labels do not take touches',
    );
    expect(find.text('OPTICAL FINDER · 0.72X'), findsOneWidget);

    // 3. X-ray: the solid camera becomes separate points.
    final solid = await capture(tester, scene);
    await tester.tap(find.byKey(const ValueKey('toggle-x-ray')));
    await run(tester, const Duration(milliseconds: 800));
    final xray = await capture(tester, scene);
    debugPrint(
      'KAMRA e2e: product solidity ${solid.solidity.toStringAsFixed(2)} '
      'solid, ${xray.solidity.toStringAsFixed(2)} as X-ray',
    );
    expect(engine.xray.value, 1);
    expect(solid.solidity, greaterThan(0.9));
    expect(xray.solidity, lessThan(solid.solidity - 0.1));
    await tester.tap(find.byKey(const ValueKey('toggle-solid')));
    await run(tester, const Duration(milliseconds: 800));
    expect((await capture(tester, scene)).solidity, greaterThan(0.9));
  });

  testWidgets('scrolling the product page scrubs the lens apart and back', (
    tester,
  ) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await run(tester, const Duration(milliseconds: 1000));
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    final scene = find.byKey(ProductPage.sceneKey);
    final scrub = page.scrub;
    final height = tester.getSize(scene).height;

    // Real drags, a third of a screen at a time, until the section is
    // pinned and half way through.
    Future<void> dragBy(double dy) async {
      await tester.timedDrag(
        find.byType(ProductPage),
        Offset(0, dy),
        const Duration(milliseconds: 300),
      );
      // Let any fling die down so the next reading is at rest.
      await run(tester, const Duration(milliseconds: 1200));
    }

    var guard = 0;
    while (scrub.progress.value < 0.45 && guard++ < 30) {
      await dragBy(-height / 3);
    }
    final half = scrub.progress.value;
    expect(half, greaterThan(0.45));
    // Progress is the scroll position, nothing else.
    expect(
      half,
      closeTo(
        ((page.scroll.offset - scrub.start) / scrub.distance).clamp(0, 1),
        1e-9,
      ),
    );
    final apart = await capture(tester, scene);
    expect(find.text('02 / EXPLODED'), findsOneWidget);

    // Scroll back up: it reassembles.
    guard = 0;
    while (scrub.progress.value > 0.02 && guard++ < 30) {
      await dragBy(height / 3);
    }
    final together = await capture(tester, scene);
    debugPrint(
      'KAMRA e2e: scrub reached ${half.toStringAsFixed(2)} then '
      '${scrub.progress.value.toStringAsFixed(2)}; picture changed by '
      '${(apart.differenceFrom(together) * 100).toStringAsFixed(1)}%',
    );
    expect(apart.differenceFrom(together), greaterThan(0.03));
  });

  testWidgets('the focus playground blurs with the aperture ring and '
      'sharpens with the ruler', (tester) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await run(tester, const Duration(milliseconds: 1000));
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    final height = tester.getSize(find.byType(ProductPage)).height;
    page.scroll.jumpTo(page.scrub.start + page.scrub.distance + height);
    await run(tester, const Duration(milliseconds: 300));
    final focus = tester.state<FocusFieldSectionState>(
      find.byType(FocusFieldSection),
    );
    final scene = find.byKey(FocusFieldSection.sceneKey);
    final dial = find.byKey(FocusFieldSection.dialKey);
    final perStop = ApertureDialPainter.pixelsPerStop(
      tester.getSize(dial).width,
    );

    // Wide open, focused at the default distance: big soft discs.
    expect(focus.state.stop, 0);
    final open = await capture(tester, scene);

    // Turn the ring all the way to f/16 with real drags: three stops a go.
    for (var i = 0; i < 3; i++) {
      await tester.timedDrag(
        dial,
        Offset(-perStop * 3, 0),
        const Duration(milliseconds: 400),
      );
      await run(tester, const Duration(milliseconds: 500));
    }
    expect(focus.state.stop, 7);
    final closed = await capture(tester, scene);
    debugPrint(
      'KAMRA e2e: focus field coverage '
      '${(open.coverage * 100).toStringAsFixed(1)}% at f/1.4, '
      '${(closed.coverage * 100).toStringAsFixed(1)}% at f/16; '
      'amber ${open.amber} -> ${closed.amber}',
    );
    // Stopped down, light is concentrated into small sharp points: far less
    // of the screen is lit.
    expect(closed.coverage, lessThan(open.coverage * 0.75));
    expect(closed.differenceFrom(open), greaterThan(0.05));

    // Back to f/1.4, then pull focus with the ruler: the picture changes.
    for (var i = 0; i < 3; i++) {
      await tester.timedDrag(
        dial,
        Offset(perStop * 3, 0),
        const Duration(milliseconds: 400),
      );
      await run(tester, const Duration(milliseconds: 500));
    }
    expect(focus.state.stop, 0);
    final before = await capture(tester, scene);
    final focusBefore = focus.state.focus;
    await tester.timedDrag(
      find.byKey(FocusFieldSection.rulerKey),
      const Offset(0, -140),
      const Duration(milliseconds: 400),
    );
    await run(tester, const Duration(milliseconds: 300));
    expect(focus.state.focus, greaterThan(focusBefore + 0.2));
    final pulled = await capture(tester, scene);
    expect(pulled.differenceFrom(before), greaterThan(0.03));
  });

  testWidgets('add to bag, open the bag, and the specs count up', (
    tester,
  ) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await run(tester, const Duration(milliseconds: 1000));

    // The count goes up only when the flying points reach the bag.
    await tester.tap(find.byKey(BuyBar.buttonKey));
    await run(tester, const Duration(milliseconds: 250));
    expect(engine.bagCount.value, 0);
    await run(tester, const Duration(milliseconds: 900));
    expect(engine.bagCount.value, 1);

    await tester.tap(find.byKey(const ValueKey('bag-pill')));
    await run(tester, const Duration(milliseconds: 700));
    expect(find.byKey(const ValueKey('bag-sheet')), findsOneWidget);
    expect(find.text(Brand.notice), findsWidgets);
    expect(find.text('PKR 189,000'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('bag-plus-0')));
    await run(tester, const Duration(milliseconds: 100));
    expect(engine.bagCount.value, 2);
    await tester.tap(find.byKey(const ValueKey('bag-close')));
    await run(tester, const Duration(milliseconds: 700));
    expect(find.byKey(const ValueKey('bag-sheet')), findsNothing);

    // Real drags all the way down the page until the specs count up.
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    var drags = 0;
    while (page.specCount.value == 0 && drags++ < 40) {
      await tester.timedDrag(
        find.byType(ProductPage),
        const Offset(0, -420),
        const Duration(milliseconds: 300),
      );
      await run(tester, const Duration(milliseconds: 500));
    }
    expect(page.specCount.value, greaterThan(0));
    await run(tester, const Duration(milliseconds: 1700));
    expect(page.specCount.value, 1);
    debugPrint('KAMRA e2e: specs counted up after $drags drags');
  });

  testWidgets('finishes, the wireframe and a lens swap, drawn by the GPU', (
    tester,
  ) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await run(tester, const Duration(milliseconds: 1000));
    final productScene = find.byKey(ProductPage.sceneKey);
    final silver = await capture(tester, productScene);

    // The paper finish: the covering turns cream.
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    page.scroll.jumpTo(300);
    await run(tester, const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('finish-paper')));
    await run(tester, const Duration(milliseconds: 800));
    page.scroll.jumpTo(0);
    await run(tester, const Duration(milliseconds: 150));
    final paper = await capture(tester, productScene);
    debugPrint(
      'KAMRA e2e: paper-white pixels silver ${silver.paper}, '
      'paper ${paper.paper}',
    );
    expect(paper.paper, greaterThan(silver.paper * 3 + 2000));

    // WIRE: thin lines instead of surfaces.
    await tester.tap(find.byKey(const ValueKey('toggle-wire')));
    await run(tester, const Duration(milliseconds: 700));
    final wire = await capture(tester, productScene);
    debugPrint(
      'KAMRA e2e: wire solidity ${wire.solidity.toStringAsFixed(2)} '
      '(solid ${paper.solidity.toStringAsFixed(2)}), '
      'coverage ${wire.coverage.toStringAsFixed(3)}',
    );
    expect(wire.coverage, lessThan(paper.coverage));
    // (On a 3x screen a 0.7 point line is two pixels wide, so lines still
    // score fairly high here; surfaces score higher.)
    expect(wire.solidity, lessThan(paper.solidity - 0.03));
    expect(wire.amber, greaterThan(50));
    await tester.tap(find.byKey(const ValueKey('toggle-solid')));
    await run(tester, const Duration(milliseconds: 700));

    // The 90: unscrew, turn round, screw on.
    final before = await capture(tester, productScene);
    page.scroll.jumpTo(300);
    await run(tester, const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('lens-90')));
    await run(tester, const Duration(milliseconds: 2200));
    expect(engine.lens.value, 2);
    expect(engine.swapping.value, isFalse);
    page.scroll.jumpTo(0);
    await run(tester, const Duration(milliseconds: 150));
    final after = await capture(tester, productScene);
    expect(after.differenceFrom(before), greaterThan(0.01));
  });

  testWidgets('Shoot: the street is drawn, exposure changes it, the shutter '
      'fills the roll', (tester) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    Navigator.of(tester.element(find.byType(HomeScreen))).push(ShootRoute());
    await run(tester, const Duration(milliseconds: 900));
    final finder = find.byKey(ShootScreen.sceneKey);
    final normal = await capture(tester, finder);
    expect(normal.coverage, greaterThan(0.2), reason: 'a lit street');
    expect(normal.amber, greaterThan(20), reason: 'the neon sign');

    // Three stops less ISO: a darker frame.
    await tester.drag(
      find.byKey(const ValueKey('dial-iso')),
      const Offset(-(kDragSlopDefault + 3 * 24 + 6), 0),
    );
    await run(tester, const Duration(milliseconds: 300));
    final dark = await capture(tester, finder);
    debugPrint(
      'KAMRA e2e: viewfinder brightness ${normal.brightness.toStringAsFixed(1)}'
      ' -> ${dark.brightness.toStringAsFixed(1)} after lowering ISO',
    );
    expect(dark.brightness, lessThan(normal.brightness));

    await tester.tap(find.byKey(ShootScreen.shutterKey));
    await run(tester, const Duration(milliseconds: 800));
    expect(engine.roll.count, 1);
  });

  testWidgets('How it is made: the draw-order pass is drawn in its ramp', (
    tester,
  ) async {
    final engine = KamraEngine(wordmark: 'KAMRA');
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await run(tester, const Duration(milliseconds: 400));
    Navigator.of(tester.element(find.byType(HomeScreen))).push(HowRoute());
    await run(tester, const Duration(milliseconds: 800));
    final how = tester.state<HowScreenState>(find.byType(HowScreen));
    how.scroll.jumpTo(how.scrub.start + how.scrub.distance * 0.7);
    await run(tester, const Duration(milliseconds: 200));
    final ordered = await capture(tester, find.byKey(HowScreen.sceneKey));
    how.scroll.jumpTo(how.scrub.start + how.scrub.distance * 0.3);
    await run(tester, const Duration(milliseconds: 200));
    final lines = await capture(tester, find.byKey(HowScreen.sceneKey));
    debugPrint(
      'KAMRA e2e: draw-order pass blue pixels ${ordered.blue}, '
      'triangle pass solidity ${lines.solidity.toStringAsFixed(2)}',
    );
    expect(ordered.blue, greaterThan(2000));
    expect(lines.solidity, lessThan(ordered.solidity));
    expect(engine.renderer.lighting, 1);
  });
}
