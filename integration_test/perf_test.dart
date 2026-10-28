// Frame times for each scene of the app, driven the way a person would use
// it. Run it with test_driver/perf_driver.dart (see that file).

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/focus_field/aperture_dial.dart';
import 'package:kamra_01/features/focus_field/focus_field_section.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/product/product_hero.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/features/how/how_screen.dart';
import 'package:kamra_01/features/shoot/shoot_screen.dart';
import 'package:kamra_01/features/shop/shop_screen.dart';
import 'package:kamra_01/main.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Let the app draw at the display's own pace, as it does for real.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('frame times per scene', (tester) async {
    final engine = KamraEngine(wordmark: Brand.name);
    await tester.pumpWidget(KamraApp(engine: engine));
    Future<void> wait(int ms) => tester.pump(Duration(milliseconds: ms));

    await binding.watchPerformance(() => wait(2600), reportKey: 'boot');
    await binding.watchPerformance(() => wait(3000), reportKey: 'home_idle');

    final pager = find.byKey(HomeScreen.pagerKey);
    final width = tester.getSize(pager).width;
    await binding.watchPerformance(() async {
      for (final dx in const <double>[-0.7, -0.7, 0.7, 0.7]) {
        await tester.timedDrag(
          pager,
          Offset(width * dx, 0),
          const Duration(milliseconds: 450),
        );
        await wait(700);
      }
    }, reportKey: 'home_paging');

    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await binding.watchPerformance(() => wait(1000), reportKey: 'glide');

    await binding.watchPerformance(() async {
      await tester.timedDrag(
        find.byKey(ProductHero.spinKey),
        const Offset(240, 0),
        const Duration(milliseconds: 180),
      );
      await wait(2500);
    }, reportKey: 'rotate');

    final page = tester.state<ProductPageState>(find.byType(ProductPage));
    page.scroll.jumpTo(page.scrub.start);
    await wait(400);
    await binding.watchPerformance(() async {
      for (final dy in const <double>[
        -300,
        -300,
        -300,
        -300,
        300,
        300,
        300,
        300,
      ]) {
        await tester.timedDrag(
          find.byType(ProductPage),
          Offset(0, dy),
          const Duration(milliseconds: 500),
        );
      }
      await wait(600);
    }, reportKey: 'exploded_scrub');

    final height = tester.getSize(find.byType(ProductPage)).height;
    page.scroll.jumpTo(page.scrub.start + page.scrub.distance + height);
    await wait(400);
    final dial = find.byKey(FocusFieldSection.dialKey);
    final perStop = ApertureDialPainter.pixelsPerStop(
      tester.getSize(dial).width,
    );
    await binding.watchPerformance(() async {
      for (final stops in const <double>[-3.5, -3.5, 3.5, 3.5]) {
        await tester.timedDrag(
          dial,
          Offset(perStop * stops, 0),
          const Duration(milliseconds: 700),
        );
        await wait(300);
      }
      await tester.timedDrag(
        find.byKey(FocusFieldSection.rulerKey),
        const Offset(0, -160),
        const Duration(milliseconds: 600),
      );
      await wait(300);
    }, reportKey: 'aperture_and_focus');

    // Back at the top: the wireframe while it turns, then a lens swap.
    page.scroll.jumpTo(0);
    await wait(300);
    await tester.tap(find.byKey(const ValueKey('toggle-wire')));
    await wait(600);
    await binding.watchPerformance(() async {
      await tester.timedDrag(
        find.byKey(ProductHero.spinKey),
        const Offset(240, 0),
        const Duration(milliseconds: 180),
      );
      await wait(2500);
    }, reportKey: 'wire_rotate');
    await tester.tap(find.byKey(const ValueKey('toggle-solid')));
    await wait(600);
    page.scroll.jumpTo(300);
    await wait(300);
    await binding.watchPerformance(() async {
      await tester.tap(find.byKey(const ValueKey('lens-90')));
      await wait(2200);
    }, reportKey: 'lens_swap');

    // Shoot: the viewfinder running, a dial turning, a focus pull and a
    // frame taken.
    Navigator.of(tester.element(find.byType(ProductPage))).push(ShootRoute());
    await wait(800);
    await binding.watchPerformance(() async {
      await wait(1500);
      await tester.timedDrag(
        find.byKey(const ValueKey('dial-aperture')),
        const Offset(-120, 0),
        const Duration(milliseconds: 600),
      );
      await tester.tap(find.byKey(ShootScreen.viewfinderKey));
      await wait(800);
      await tester.tap(find.byKey(ShootScreen.shutterKey));
      await wait(900);
    }, reportKey: 'shoot');

    // How it is made: scrolling through every pass.
    Navigator.of(tester.element(find.byType(ShootScreen))).push(HowRoute());
    await wait(800);
    final how = tester.state<HowScreenState>(find.byType(HowScreen));
    how.scroll.jumpTo(how.scrub.start);
    await wait(300);
    await binding.watchPerformance(() async {
      for (var i = 0; i < 6; i++) {
        await tester.timedDrag(
          find.byType(HowScreen),
          const Offset(0, -330),
          const Duration(milliseconds: 500),
        );
      }
      await wait(400);
    }, reportKey: 'how_scrub');

    // The shop: every tile turning while the grid scrolls.
    Navigator.of(tester.element(find.byType(HowScreen))).push(ShopRoute());
    await wait(800);
    await binding.watchPerformance(() async {
      await wait(1000);
      await tester.timedDrag(
        find.byType(ShopScreen),
        const Offset(0, -400),
        const Duration(milliseconds: 600),
      );
      await wait(1000);
    }, reportKey: 'shop');
  });
}
