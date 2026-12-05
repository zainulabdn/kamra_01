import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/boot/boot_screen.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/product/buy_bar.dart';
import 'package:kamra_01/features/product/product_hero.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';

import '../helpers.dart';

void main() {
  testWidgets('with reduced motion: no boot, no idle spin, no glide, no '
      'coasting, no flying points, no count-up', (tester) async {
    usePhoneScreen(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine));
    await tester.pump();

    // The boot is skipped.
    expect(find.byType(BootScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    // The camera does not turn by itself.
    final yaw = engine.hero.yaw;
    await tester.pump(const Duration(seconds: 1));
    expect(engine.hero.yaw, yaw);

    // The product page fades in; the camera does not glide.
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    expect(page.scene.glide, isFalse);
    for (var t = 0; t < 900; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Figures are there from the start.
    expect(page.specCount.value, 1);

    // A fling stops where the finger leaves it (within one detent).
    final before = engine.hero.yaw;
    await tester.fling(
      find.byKey(ProductHero.spinKey),
      const Offset(200, 0),
      1500,
    );
    final released = engine.hero.yaw;
    for (var t = 0; t < 1500; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(released, greaterThan(before + 1));
    expect((engine.hero.yaw - released).abs(), lessThan(0.27));

    // Adding to the bag counts at once.
    await tester.tap(find.byKey(BuyBar.buttonKey));
    await tester.pump();
    expect(engine.bagCount.value, 1);
    for (var t = 0; t < 2000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}
