import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/product/hotspots.dart';
import 'package:kamra_01/features/product/product_hero.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/motion/haptics.dart';
import 'package:kamra_01/motion/inertia.dart';

import '../helpers.dart';

void main() {
  late KamraEngine engine;
  final spin = find.byKey(ProductHero.spinKey);

  Future<void> settle(WidgetTester tester, [int ms = 900]) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<ProductHeroState> openProduct(WidgetTester tester) async {
    usePhoneScreen(tester);
    engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await settle(tester);
    return tester.state<ProductHeroState>(find.byType(ProductHero));
  }

  ScrollController scrollOf(WidgetTester tester) =>
      tester.state<ProductPageState>(find.byType(ProductPage)).scroll;

  testWidgets('a horizontal drag turns the camera and does not scroll', (
    tester,
  ) async {
    final hero = await openProduct(tester);
    final yaw = engine.hero.yaw, pitch = engine.hero.pitch;
    final gesture = await tester.startGesture(tester.getCenter(spin));
    await gesture.moveBy(const Offset(30, 0)); // wins the horizontal drag
    await tester.pump();
    final started = engine.hero.yaw;
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(
      engine.hero.yaw - started,
      closeTo(100 * ProductHeroState.radiansPerPixel, 1e-9),
    );
    expect(started, greaterThanOrEqualTo(yaw));
    expect(scrollOf(tester).offset, 0);
    // Once turning, moving the same finger up and down tilts it.
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(engine.hero.pitch, greaterThan(pitch));
    await gesture.moveBy(const Offset(0, 2000));
    await tester.pump();
    expect(engine.hero.pitch, Spin.maxPitch);
    expect(scrollOf(tester).offset, 0);
    await gesture.up();
    await settle(tester, 1500);
    expect(hero.spin.moving, isFalse);
  });

  testWidgets('a vertical drag scrolls the page and leaves the camera alone', (
    tester,
  ) async {
    await openProduct(tester);
    final yaw = engine.hero.yaw, pitch = engine.hero.pitch;
    await tester.drag(spin, const Offset(0, -200));
    await tester.pump();
    expect(scrollOf(tester).offset, greaterThan(150));
    expect(engine.hero.yaw, yaw);
    expect(engine.hero.pitch, pitch);
  });

  testWidgets('a fling coasts, ticks at each detent, and rests on one', (
    tester,
  ) async {
    final hero = await openProduct(tester);
    final played = <String>[];
    var clock = 0;
    Haptics.now = () => clock;
    Haptics.onPlay = played.add;
    addTearDown(() {
      Haptics.onPlay = null;
      Haptics.now = () => DateTime.now().millisecondsSinceEpoch;
    });
    final start = engine.hero.yaw;

    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (e, _) =>
        rebuilt.add('${e.widget.runtimeType}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    await tester.fling(spin, const Offset(260, 0), 1400);
    var frames = 0;
    while (hero.spin.moving) {
      clock += 16;
      await tester.pump(const Duration(milliseconds: 16));
      expect(++frames, lessThan(600));
      if (hero.spin.moving) {
        expect(rebuilt, isEmpty, reason: 'no rebuilds while spinning');
      }
    }
    debugOnRebuildDirtyWidget = null;

    final travelled = engine.hero.yaw - start;
    expect(travelled, greaterThan(260 * ProductHeroState.radiansPerPixel + 1));
    final detents = engine.hero.yaw / Spin.detent;
    expect(detents, closeTo(detents.roundToDouble(), 1e-6));
    // One tick per detent passed, give or take the rate limit.
    final passed = (travelled / Spin.detent).floor();
    final ticks = played.where((k) => k == 'tick').length;
    expect(ticks, inInclusiveRange(passed ~/ 2, passed + 1));
    expect(ticks, greaterThan(3));

    // The readout and the screen-reader value agree with the pose.
    final degrees = (engine.hero.yaw * 180 / math.pi).round() % 360;
    expect(
      tester.getSemantics(spin),
      matchesSemantics(
        label: 'KAMRA 01, 360 degree view',
        value: '$degrees degrees',
        increasedValue: '${(degrees + 30) % 360} degrees',
        decreasedValue: '${(degrees + 330) % 360} degrees',
        isSlider: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        // The drag surface also offers itself to "scroll" gestures.
        hasScrollLeftAction: true,
        hasScrollRightAction: true,
      ),
    );
  });

  testWidgets('screen-reader actions turn the camera one detent at a time', (
    tester,
  ) async {
    final hero = await openProduct(tester);
    final semantics = tester.ensureSemantics();
    await settle(tester, 100);
    final node = find.semantics.byLabel('KAMRA 01, 360 degree view');
    tester.semantics.performAction(node, SemanticsAction.increase);
    await settle(tester, 1500);
    final first = hero.spin.yaw / Spin.detent;
    expect(first, closeTo(first.roundToDouble(), 1e-6));
    tester.semantics.performAction(node, SemanticsAction.decrease);
    await settle(tester, 1500);
    expect(hero.spin.yaw / Spin.detent, closeTo(first - 1, 1e-6));
    semantics.dispose();
  });

  testWidgets('hotspots stay glued to their point on the model', (
    tester,
  ) async {
    await openProduct(tester);
    final out = Float32List(3);
    final checked = <int>{};
    for (final (yaw, pitch) in [(0.3, 0.17), (-0.6, 0.4), (0.9, 0.05)]) {
      engine.hero
        ..yaw = yaw
        ..pitch = pitch
        ..markChanged();
      await tester.pump();
      for (var i = 0; i < hotspots.length; i++) {
        final dot = find.byKey(ValueKey('hotspot-$i'));
        // Where the renderer itself put that point in the frame just drawn.
        final a = hotspots[i].anchor;
        engine.renderer.projector.project(
          a[0],
          a[1],
          a[2] - Kamra01.pivotRest,
          out,
          0,
        );
        if (dot.hitTestable().evaluate().isEmpty) continue;
        checked.add(i);
        final centre = tester.getCenter(dot);
        expect(centre.dx, closeTo(out[0], 0.01), reason: hotspots[i].name);
        expect(centre.dy, closeTo(out[1], 0.01), reason: hotspots[i].name);
      }
    }
    expect(checked, {0, 1, 2}, reason: 'every hotspot was on screen once');
    // The viewfinder faces forward: from the front it shows...
    engine.hero
      ..yaw = 0
      ..pitch = 0.1
      ..markChanged();
    await tester.pump();
    expect(find.byKey(const ValueKey('hotspot-2')).hitTestable(), findsOne);
    // ...and from behind it is gone.
    engine.hero
      ..yaw = math.pi
      ..markChanged();
    await tester.pump();
    expect(find.byKey(const ValueKey('hotspot-2')).hitTestable(), findsNothing);
  });

  testWidgets('tapping a hotspot shows its one-line label, kept on screen', (
    tester,
  ) async {
    final hero = await openProduct(tester);
    engine.hero
      ..yaw = 0.3
      ..pitch = 0.2
      ..markChanged();
    await tester.pump();
    final screen = tester.getRect(find.byType(ProductPage));
    for (var i = 0; i < hotspots.length; i++) {
      await tester.tap(find.byKey(ValueKey('hotspot-$i')));
      await settle(tester, 300);
      expect(hero.openHotspot.value, i);
      final label = find.byKey(ValueKey('hotspot-label-$i'));
      final box = tester.getRect(label);
      expect(box.left, greaterThanOrEqualTo(screen.left + 15.9));
      expect(box.right, lessThanOrEqualTo(screen.right - 15.9));
      expect(box.height, lessThan(40), reason: 'one line');
      // Just under its dot.
      final dot = tester.getRect(find.byKey(ValueKey('hotspot-$i')));
      expect(box.top, closeTo(dot.bottom - 6, 0.5));
    }
    // Tapping the open one again closes it.
    await tester.tap(find.byKey(const ValueKey('hotspot-2')));
    await tester.pump();
    expect(hero.openHotspot.value, -1);
  });

  testWidgets('the toggle cross-fades to the point cloud and back', (
    tester,
  ) async {
    await openProduct(tester);
    final played = <String>[];
    Haptics.onPlay = played.add;
    addTearDown(() => Haptics.onPlay = null);
    expect(engine.xray.value, 0);

    await tester.tap(find.byKey(const ValueKey('toggle-x-ray')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(engine.xray.value, inExclusiveRange(0.0, 1.0));
    await settle(tester, 500);
    expect(engine.xray.value, 1);
    expect(played, ['toggle']);
    // Hotspots hide in X-ray mode.
    expect(find.byKey(const ValueKey('hotspot-0')).hitTestable(), findsNothing);
    // The scene paints the cloud without error at both ends and in between.
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(ProductPage.sceneKey),
    );
    expect(boundary.debugNeedsPaint, isFalse);

    await tester.tap(find.byKey(const ValueKey('toggle-solid')));
    await settle(tester, 600);
    expect(engine.xray.value, 0);
    expect(find.byKey(const ValueKey('hotspot-0')).hitTestable(), findsOne);
    // Tapping the side that is already chosen does nothing.
    await tester.tap(find.byKey(const ValueKey('toggle-solid')));
    await tester.pump();
    expect(played, ['toggle', 'toggle']);
  });
}
