import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/pills.dart';
import 'package:kamra_01/app/wordmark.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/focus_field/focus_field_section.dart';
import 'package:kamra_01/features/home/hero_cards.dart';
import 'package:kamra_01/features/home/home_layout.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/product/buy_bar.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/features/scene_layout.dart';
import 'package:kamra_01/main.dart';

/// Phones from small to large, in logical pixels, with their safe areas.
const _phones = <String, (Size, EdgeInsets)>{
  'small Android 360x640': (Size(360, 640), EdgeInsets.only(top: 24)),
  'iPhone SE 375x667': (Size(375, 667), EdgeInsets.only(top: 20)),
  'iPhone 17 402x874': (Size(402, 874), EdgeInsets.only(top: 62, bottom: 34)),
  'large Android 412x915': (
    Size(412, 915),
    EdgeInsets.only(top: 36, bottom: 24),
  ),
  'iPhone Pro Max 440x956': (
    Size(440, 956),
    EdgeInsets.only(top: 62, bottom: 34),
  ),
};

void main() {
  for (final MapEntry(key: name, value: (size, inset)) in _phones.entries) {
    testWidgets('fits $name with nothing overlapping or cut off', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(
          top: inset.top * 3,
          bottom: inset.bottom * 3,
        );
      addTearDown(tester.view.reset);
      final engine = KamraEngine(wordmark: 'KAMRA', points: 1000);
      await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
      await tester.pump();
      final screen = Offset.zero & size;

      // --- Home ---
      final wordmark = tester.getRect(find.byType(Wordmark));
      final bag = tester.getRect(find.byType(BagPill));
      expect(wordmark.top, greaterThanOrEqualTo(inset.top));
      expect(bag.top, greaterThanOrEqualTo(inset.top));
      expect(bag.right, lessThanOrEqualTo(size.width));
      final label = tester.getRect(find.text(heroCards[0].label));
      final explore = tester.getRect(find.byKey(const ValueKey('explore-0')));
      expect(explore.bottom, lessThan(size.height - inset.bottom - 40));
      expect(screen.contains(explore.topLeft), isTrue);
      // The camera sits between the top bar and the card text.
      final at = Placement();
      SceneLayout.home(
        size,
        inset.top,
        inset.bottom +
            HomeLayout.bottomReserve(size.width, TextScaler.noScaling),
        0,
        0,
        at,
      );
      expect(at.cy - 49 * at.scale, greaterThanOrEqualTo(bag.bottom - 8));
      expect(
        at.cy + 44 * at.scale,
        lessThanOrEqualTo(label.top),
        reason: 'camera bottom against the card text',
      );
      // And it is not tiny: at least 45% of the screen width.
      expect(at.scale * 134, greaterThan(size.width * 0.45));
      // All three cards fit when they are in view.
      final home = tester.state<HomeScreenState>(find.byType(HomeScreen));
      for (var card = 1; card < 3; card++) {
        await tester.fling(
          find.byKey(HomeScreen.pagerKey),
          Offset(-size.width * 0.6, 0),
          900,
        );
        for (var t = 0; t < 900; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(home.page.value, card);
        final top = tester.getRect(find.text(heroCards[card].label)).top;
        expect(top, greaterThan(bag.bottom));
      }

      // --- Product page ---
      await tester.tap(find.byKey(const ValueKey('explore-2')));
      for (var t = 0; t < 900; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final page = tester.state<ProductPageState>(find.byType(ProductPage));
      final bar = tester.getRect(find.byType(BuyBar));
      expect(bar.bottom, size.height);
      expect(
        tester.getRect(find.byKey(BuyBar.buttonKey)).bottom,
        lessThanOrEqualTo(size.height - inset.bottom),
      );
      // Hero controls are above the pinned bar.
      expect(
        tester.getRect(find.byKey(const ValueKey('toggle-x-ray'))).bottom,
        lessThan(bar.top),
      );
      // Walk the whole page: nothing throws at any scroll position.
      final end = page.scroll.position.maxScrollExtent;
      for (var offset = 0.0; offset < end; offset += size.height * 0.45) {
        page.scroll.jumpTo(offset);
        await tester.pump();
      }
      page.scroll.jumpTo(end);
      await tester.pump();
      // The focus playground keeps its dial above the pinned bar.
      page.scroll.jumpTo(page.scrub.start + page.scrub.distance + size.height);
      await tester.pump();
      final dial = tester.getRect(find.byKey(FocusFieldSection.dialKey));
      expect(dial.bottom, lessThanOrEqualTo(bar.top));
      final scene = tester.getRect(find.byKey(FocusFieldSection.sceneKey));
      expect(scene.height, greaterThan(90), reason: 'room left for the scene');
      // The exploded captions are above the pinned bar too.
      page.scroll.jumpTo(page.scrub.start + page.scrub.distance * 0.5);
      await tester.pump();
      expect(
        tester.getRect(find.text('Nine-blade iris')).bottom,
        lessThan(bar.top),
      );
      // (Any overflow or layout error above would have failed the test.)
    });
  }
}
