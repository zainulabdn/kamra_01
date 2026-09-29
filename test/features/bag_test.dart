import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/product/buy_bar.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/features/product/specs_section.dart';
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

  Future<void> pumpHome(WidgetTester tester) async {
    usePhoneScreen(tester);
    engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await tester.pump();
  }

  Future<ProductPageState> openProduct(WidgetTester tester) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    await settle(tester);
    return tester.state<ProductPageState>(find.byType(ProductPage));
  }

  test('prices are written with thousands separators', () {
    expect(formatPrice(1890), r'$1,890');
    expect(formatPrice(37800), r'$37,800');
    expect(formatPrice(189000), r'$189,000');
    expect(formatPrice(1890000), r'$1,890,000');
    expect(formatPrice(999), r'$999');
    expect(formatPrice(0), r'$0');
  });

  testWidgets('Add to bag: the button becomes a tick, points fly to the bag, '
      'and the count goes up when they land', (tester) async {
    await openProduct(tester);
    final played = <String>[];
    Haptics.onPlay = played.add;
    addTearDown(() => Haptics.onPlay = null);
    final button = find.byKey(BuyBar.buttonKey);
    // The bar is pinned to the bottom, above the home indicator.
    final screen = tester.getRect(find.byType(ProductPage));
    expect(tester.getRect(find.byType(BuyBar)).bottom, screen.bottom);
    expect(find.text(formatPrice(cameraPrice(kKitLens))), findsWidgets);

    await tester.tap(button);
    await tester.pump();
    expect(played, ['confirm']);
    expect(engine.bagCount.value, 0, reason: 'not until the points arrive');
    await tester.pump(const Duration(milliseconds: 300));
    expect(engine.bagCount.value, 0);
    // A second tap while it is busy is ignored.
    await tester.tap(button);
    await tester.pump();
    expect(played, ['confirm']);
    await settle(tester, 600);
    expect(engine.bagCount.value, 1);
    // The button returns to "Add to bag" by itself.
    await settle(tester, 1300);
    await tester.tap(button);
    await settle(tester, 2000);
    expect(engine.bagCount.value, 2);
    expect(played, ['confirm', 'confirm']);
  });

  testWidgets('the bag sheet shows the item, quantity, total and the notice', (
    tester,
  ) async {
    await openProduct(tester);
    engine.bag
      ..add(kCamera, finish: 0, lens: kKitLens)
      ..add(kCamera, finish: 0, lens: kKitLens);
    await tester.tap(find.byKey(const ValueKey('bag-pill')));
    await settle(tester, 500);
    expect(find.byKey(const ValueKey('bag-sheet')), findsOneWidget);
    expect(find.text(Brand.notice), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('bag-total'))).data,
      r'$3,780',
    );

    await tester.tap(find.byKey(const ValueKey('bag-plus-0')));
    await tester.pump();
    expect(engine.bagCount.value, 3);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('bag-total'))).data,
      r'$5,670',
    );
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('bag-minus-0')));
      await tester.pump();
    }
    // Empty: no item row, but the notice is still there.
    expect(engine.bagCount.value, 0);
    expect(find.text('Nothing in the bag yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('bag-total')), findsNothing);
    expect(find.byKey(const ValueKey('bag-notice')), findsOneWidget);
    // No checkout of any kind.
    for (final word in ['Checkout', 'Pay', 'Buy', 'Order']) {
      expect(find.textContaining(word), findsNothing);
    }

    await tester.tap(find.byKey(const ValueKey('bag-close')));
    await settle(tester, 500);
    expect(find.byKey(const ValueKey('bag-sheet')), findsNothing);
  });

  testWidgets('a camera in another finish or with another lens is its own '
      'line, and accessories sit beside it', (tester) async {
    await openProduct(tester);
    engine.bag
      ..add(kCamera, finish: 0, lens: kKitLens)
      ..add(kCamera, finish: 2, lens: 2)
      ..add(itemById('hood'))
      ..add(itemById('hood'));
    await tester.tap(find.byKey(const ValueKey('bag-pill')));
    await settle(tester, 500);
    expect(find.text('SILVER · 35 F/1.4'), findsOneWidget);
    expect(find.text('PAPER · 90 F/2.4'), findsOneWidget);
    expect(find.text('LENS HOOD'), findsOneWidget);
    expect(engine.bagCount.value, 4);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('bag-total'))).data,
      formatPrice(
        cameraPrice(kKitLens) + cameraPrice(2) + 2 * itemById('hood').price,
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('bag-qty-2'))).data,
      '02',
    );
  });

  testWidgets('the bag opens from Home too', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('bag-pill')));
    await settle(tester, 500);
    expect(find.text('Nothing in the bag yet.'), findsOneWidget);
    expect(find.text(Brand.notice), findsOneWidget);
  });

  testWidgets('the specification figures count up when they scroll into view', (
    tester,
  ) async {
    final page = await openProduct(tester);
    expect(page.specCount.value, 0);
    // Scroll in steps, as a finger would, until the grid is on screen.
    final specs = find.byType(SpecsSection);
    var steps = 0;
    while (page.specCount.value == 0 && !page.specCount.isAnimating) {
      final end = page.scroll.position.maxScrollExtent;
      page.scroll.jumpTo(math.min(page.scroll.offset + 200, end));
      await tester.pump();
      expect(++steps, lessThan(60), reason: 'never counted up');
    }
    expect(tester.getTopLeft(specs).dy, lessThan(874 * 0.7));
    // It starts at the end of that frame; the next frame is its first tick.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(page.specCount.value, inExclusiveRange(0.0, 1.0));
    await settle(tester, 1400);
    expect(page.specCount.value, 1);
    // Every figure is announced with its final value.
    for (final spec in kSpecs) {
      expect(find.bySemanticsLabel(spec.spoken), findsOneWidget);
    }
    expect(kSpecs.length.isEven, isTrue);
    // The last thing on the page clears the pinned bar.
    page.scroll.jumpTo(page.scroll.position.maxScrollExtent);
    await tester.pump();
    expect(
      tester.getRect(find.text(Brand.notice)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(BuyBar)).top + 0.01),
    );
  });
}
