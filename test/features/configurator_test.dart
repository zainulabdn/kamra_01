import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/engine/finishes.dart';
import 'package:kamra_01/features/product/buy_bar.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/motion/haptics.dart';
import 'package:kamra_01/store/catalog.dart';

import '../helpers.dart';

void main() {
  late KamraEngine engine;

  Future<void> settle(WidgetTester tester, [int ms = 900]) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<ProductPageState> openProduct(
    WidgetTester tester, {
    bool reduceMotion = false,
  }) async {
    usePhoneScreen(tester);
    engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(disableAnimations: reduceMotion),
        child: KamraApp(engine: engine, skipBoot: true),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await settle(tester);
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    // Bring the choices into view.
    page.scroll.jumpTo(300);
    await tester.pump();
    return page;
  }

  /// Base colour of a part on the camera as drawn now, as 0xRRGGBB.
  int colourOf(String part) {
    final r = engine.renderer, i = engine.model.indexOf(part);
    int c(int k) => (r.baseColor[i * 3 + k] * 255).round();
    return c(0) << 16 | c(1) << 8 | c(2);
  }

  testWidgets('a finish blends the camera into its new colours', (
    tester,
  ) async {
    await openProduct(tester);
    final played = <String>[];
    Haptics.onPlay = played.add;
    addTearDown(() => Haptics.onPlay = null);
    expect(colourOf('top plate'), 0xA6A6AB);

    await tester.tap(find.byKey(const ValueKey('finish-graphite')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(engine.finish.value, 1);
    expect(played, ['toggle']);
    final midway = colourOf('top plate');
    expect(midway, isNot(0xA6A6AB), reason: 'blending');
    expect(midway, isNot(0x2E2E33), reason: 'not there yet');
    await settle(tester, 500);
    expect(colourOf('top plate'), 0x2E2E33);
    expect(find.text('GRAPHITE'), findsOneWidget);
    // Every lens variant wears it, so swapping lenses keeps the finish.
    for (final v in engine.variants) {
      final i = v.model.indexOf('top plate');
      expect((v.renderer.baseColor[i * 3] * 255).round(), 0x2E);
    }

    await tester.tap(find.byKey(const ValueKey('finish-paper')));
    await settle(tester, 600);
    expect(colourOf('body'), kFinishes[2].colors['body']! & 0xFFFFFF);
  });

  testWidgets('WIRE fades the solid camera into its edges', (tester) async {
    final page = await openProduct(tester);
    page.scroll.jumpTo(0);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('toggle-wire')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(engine.wire.value, inExclusiveRange(0.0, 1.0));
    await settle(tester, 400);
    expect(engine.wire.value, 1);
    expect(engine.xray.value, 0);
    expect(engine.variant.wire.edges, greaterThan(4000));
    expect(
      engine.variant.wire.edges,
      lessThan(engine.variant.wire.edgeCount),
      reason: 'edges between two hidden faces are left out',
    );
    // Straight across to X-ray: one fades in as the other fades out.
    await tester.tap(find.byKey(const ValueKey('toggle-x-ray')));
    await settle(tester, 500);
    expect(engine.wire.value, 0);
    expect(engine.xray.value, 1);
  });

  testWidgets('a lens swap unscrews, turns the camera round, exchanges the '
      'lens behind its back and screws the new one on', (tester) async {
    final page = await openProduct(tester);
    final played = <String>[];
    Haptics.onPlay = played.add;
    addTearDown(() => Haptics.onPlay = null);

    await tester.tap(find.byKey(const ValueKey('lens-90')));
    await tester.pump();
    expect(engine.swapping.value, isTrue);
    expect(played, ['tick']);

    var switchedAt = -1.0;
    var mostOut = 0.0;
    while (page.swap.running) {
      final before = engine.lens.value;
      await tester.pump(const Duration(milliseconds: 16));
      mostOut = math.max(mostOut, engine.renderer.lensShift);
      if (before != engine.lens.value) {
        // The camera shows its back when the lens changes.
        switchedAt = engine.hero.yaw % (2 * math.pi);
      }
    }
    await tester.pump();
    expect(engine.lens.value, 2);
    expect(switchedAt, closeTo(math.pi, 0.25));
    expect(mostOut, greaterThan(10), reason: 'it came out before turning');
    expect(engine.swapping.value, isFalse);
    expect(engine.renderer.lensShift, 0);
    expect(engine.renderer.lensTwist, 0);
    expect(played, ['tick', 'confirm']);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('buy-price'))).data,
      formatPrice(cameraPrice(2)),
    );
    for (final v in engine.variants) {
      expect(v.renderer.lensShift, 0, reason: 'nothing left unscrewed');
    }

    // Into the bag as configured.
    await tester.tap(find.byKey(BuyBar.buttonKey));
    await settle(tester, 1200);
    final line = engine.bag.lines.single;
    expect(line.lens, 2);
    expect(line.finish, 0);
    expect(line.unitPrice, cameraPrice(2));
  });

  testWidgets('with reduced motion the lens simply changes', (tester) async {
    await openProduct(tester, reduceMotion: true);
    await tester.tap(find.byKey(const ValueKey('lens-28')));
    await tester.pump();
    expect(engine.lens.value, 0);
    expect(engine.swapping.value, isFalse);
  });
}
