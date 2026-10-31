import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/boot/boot_sequence.dart';
import 'package:kamra_01/features/home/hero_cards.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/motion/reveal.dart';

import '../helpers.dart';

void main() {
  late KamraEngine engine;

  Future<HomeScreenState> pumpHome(WidgetTester tester) async {
    usePhoneScreen(tester);
    engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await tester.pump();
    return tester.state<HomeScreenState>(find.byType(HomeScreen));
  }

  Future<void> settle(WidgetTester tester, [int ms = 900]) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets(
    'starts on the camera card in the resting pose and turns slowly',
    (tester) async {
      final home = await pumpHome(tester);
      expect(home.page.value, 0);
      expect(engine.hero.pitch, BootSequence.pitch);
      final yaw = engine.hero.yaw;
      await settle(tester, 1000);
      expect(
        engine.hero.yaw - yaw,
        closeTo(HomeScreenState.idleSpin, 0.03),
        reason: 'one second of idle spin',
      );
      for (final card in heroCards) {
        expect(find.text(card.headline), findsOneWidget);
      }
    },
  );

  testWidgets('swiping pages between the three cards and snaps to them', (
    tester,
  ) async {
    final home = await pumpHome(tester);
    final width = tester.getSize(find.byType(HomeScreen)).width;
    await tester.fling(
      find.byKey(HomeScreen.pagerKey),
      Offset(-width * 0.6, 0),
      800,
    );
    await settle(tester);
    expect(home.page.value, 1);
    await tester.fling(
      find.byKey(HomeScreen.pagerKey),
      Offset(-width * 0.6, 0),
      800,
    );
    await settle(tester);
    expect(home.page.value, 2);
    // Only the card in view can be explored.
    expect(find.byKey(const ValueKey('explore-2')).hitTestable(), findsOne);
    expect(find.byKey(const ValueKey('explore-0')).hitTestable(), findsNothing);
    // A short, slow drag springs back.
    await tester.drag(find.byKey(HomeScreen.pagerKey), Offset(width * 0.2, 0));
    await settle(tester);
    expect(home.page.value, 2);
  });

  testWidgets('paging rebuilds no widget at all', (tester) async {
    final home = await pumpHome(tester);
    await settle(tester, 200);
    final width = tester.getSize(find.byType(HomeScreen)).width;
    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (element, builtOnce) =>
        rebuilt.add('${element.widget.runtimeType}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    // Drag slowly through a whole page, frame by frame, then let it settle.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(HomeScreen.pagerKey)),
    );
    for (var i = 0; i < 30; i++) {
      await gesture.moveBy(Offset(-width / 40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(home.page.value, greaterThan(0.5));
    await gesture.up();
    await settle(tester);
    expect(home.page.value, 1);

    debugOnRebuildDirtyWidget = null;
    expect(rebuilt, isEmpty, reason: 'widgets rebuilt while paging');
    expect(home.buildCount, 1);
  });

  RenderLineReveal headline(WidgetTester tester, int card) =>
      tester.renderObject(
        find.ancestor(
          of: find.text(heroCards[card].headline),
          matching: find.byType(LineReveal),
        ),
      );

  testWidgets('the card text arrives when Home appears, then follows the '
      'pager both ways', (tester) async {
    final home = await pumpHome(tester);
    expect(headline(tester, 0).t, lessThan(0.5), reason: 'still arriving');
    await settle(tester, 1500);
    expect(headline(tester, 0).t, 1);
    expect(headline(tester, 1).t, 0, reason: 'a page away, not there yet');

    // Part of the way to the next card: the first headline sinks with the
    // finger, exactly as far as the pager has gone.
    final width = tester.getSize(find.byType(HomeScreen)).width;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(HomeScreen.pagerKey)),
    );
    await gesture.moveBy(Offset(-width * 0.3, 0));
    await tester.pump();
    final p = home.page.value;
    expect(p, inExclusiveRange(0.1, 0.4));
    expect(headline(tester, 0).t, closeTo(span(1 - p, 0.45, 0.95), 1e-9));
    expect(headline(tester, 0).t, inExclusiveRange(0, 1));
    // And back: it rises again.
    await gesture.moveBy(Offset(width * 0.3, 0));
    await tester.pump();
    expect(headline(tester, 0).t, greaterThan(0.95));
    await gesture.up();
    await settle(tester);
    expect(headline(tester, 0).t, 1);
  });

  testWidgets('with reduced motion the card text is simply there', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpHome(tester);
    expect(headline(tester, 0).t, 1);
    final width = tester.getSize(find.byType(HomeScreen)).width;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(HomeScreen.pagerKey)),
    );
    await gesture.moveBy(Offset(-width * 0.4, 0));
    await tester.pump();
    expect(headline(tester, 0).t, 1);
    expect(headline(tester, 1).t, 1);
    await gesture.up();
    await settle(tester);
  });

  testWidgets('Explore opens the product page and hands the camera over', (
    tester,
  ) async {
    await pumpHome(tester);
    await settle(tester, 100);
    expect(engine.heroOwner.value, KamraEngine.homeOwnsHero);

    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    // From the first frame the product page draws the camera, not Home.
    expect(engine.heroOwner.value, KamraEngine.productOwnsHero);
    expect(engine.xray.value, 0);
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    expect(page.scene.glide, isTrue);
    expect(page.scene.card, 0);

    // Home leaves the pose alone while the product page has the camera.
    final yaw = engine.hero.yaw;
    await settle(tester, 900);
    expect(engine.hero.yaw, yaw);
    expect(find.text('01 / 360'), findsOneWidget);

    // Back: it glides home and Home takes the camera again.
    await tester.tap(find.byKey(const ValueKey('back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(page.scene.glide, isTrue);
    expect(engine.heroOwner.value, KamraEngine.productOwnsHero);
    await settle(tester, 900);
    expect(find.byType(ProductPage), findsNothing);
    expect(engine.heroOwner.value, KamraEngine.homeOwnsHero);
    await settle(tester, 300);
    expect(engine.hero.yaw, greaterThan(yaw));
  });

  testWidgets('the X-ray card opens the product page as a point cloud; the '
      'lens card cross-fades', (tester) async {
    final home = await pumpHome(tester);
    final width = tester.getSize(find.byType(HomeScreen)).width;
    Future<void> next() async {
      await tester.fling(
        find.byKey(HomeScreen.pagerKey),
        Offset(-width * 0.6, 0),
        800,
      );
      await settle(tester);
    }

    await next();
    expect(home.page.value, 1);
    await tester.tap(find.byKey(const ValueKey('explore-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    var page = tester.state<ProductPageState>(find.byType(ProductPage));
    expect(page.scene.glide, isFalse);
    expect(engine.heroOwner.value, KamraEngine.homeOwnsHero);
    expect(engine.xray.value, 0);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('back')));
    await settle(tester);

    await next();
    expect(home.page.value, 2);
    await tester.tap(find.byKey(const ValueKey('explore-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    page = tester.state<ProductPageState>(find.byType(ProductPage));
    expect(page.scene.glide, isTrue);
    expect(engine.xray.value, 1);
    expect(engine.heroOwner.value, KamraEngine.productOwnsHero);
    await settle(tester);

    // Scrolled down, the camera is no longer in its hero place: leaving
    // fades instead of gliding, and Home takes the camera back at once.
    page.scroll.jumpTo(300);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(page.scene.glide, isFalse);
    expect(engine.heroOwner.value, KamraEngine.homeOwnsHero);
    await settle(tester);
    expect(find.byType(ProductPage), findsNothing);
  });
}
