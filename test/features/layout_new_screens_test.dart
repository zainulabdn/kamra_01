import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/bag/bag_sheet.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/how/how_screen.dart';
import 'package:kamra_01/features/menu/menu_screen.dart';
import 'package:kamra_01/features/roll/roll_screen.dart';
import 'package:kamra_01/features/shoot/shoot_screen.dart';
import 'package:kamra_01/features/shop/item_page.dart';
import 'package:kamra_01/features/shop/shop_screen.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/store/catalog.dart';
import 'package:kamra_01/store/shot.dart';

/// The smallest and the largest phone in the main layout test.
const _phones = <String, (Size, EdgeInsets)>{
  'small Android 360x640': (Size(360, 640), EdgeInsets.only(top: 24)),
  'iPhone Pro Max 440x956': (
    Size(440, 956),
    EdgeInsets.only(top: 62, bottom: 34),
  ),
};

void main() {
  for (final MapEntry(key: name, value: (size, inset)) in _phones.entries) {
    testWidgets('every new screen fits $name without overflowing', (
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
      // With a screen reader on, so semantics mistakes fail here too.
      final semantics = tester.ensureSemantics();
      final engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
      engine.roll.take(
        const ShotSettings(
          lens: 1,
          fNumber: 2.8,
          shutter: 1 / 30,
          iso: 3200,
          focus: 4,
        ),
      );
      engine.bag
        ..add(kCamera, finish: 2, lens: 2)
        ..add(itemById('flash'));
      await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
      await tester.pump();
      final home = tester.element(find.byType(HomeScreen));
      final routes = <String, Route<void> Function()>{
        'shoot': ShootRoute.new,
        'roll': RollRoute.new,
        'shop': ShopRoute.new,
        'lens page': () => ItemRoute(itemById('lens-28')),
        'accessory page': () => ItemRoute(itemById('grip')),
        'menu': MenuRoute.new,
        'how': HowRoute.new,
      };
      for (final MapEntry(key: screen, value: route) in routes.entries) {
        Navigator.of(home).push(route());
        for (var t = 0; t < 700; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull, reason: screen);
        if (screen == 'shoot') {
          // Every dial at both ends of its travel.
          for (final dial in ['aperture', 'shutter', 'iso']) {
            for (final dx in [-600.0, 600.0]) {
              await tester.drag(
                find.byKey(ValueKey('dial-$dial')),
                Offset(dx, 0),
              );
              await tester.pump();
              expect(tester.takeException(), isNull, reason: '$dial at end');
            }
          }
        }
        Navigator.of(home).pop();
        for (var t = 0; t < 500; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      // The bag with a line of each kind.
      showBagSheet(home);
      for (var t = 0; t < 500; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull, reason: 'bag');
      semantics.dispose();
    });
  }
}
