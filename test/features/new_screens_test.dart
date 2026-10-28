import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/home/hero_cards.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/features/how/how_screen.dart';
import 'package:kamra_01/features/menu/menu_screen.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/features/roll/roll_screen.dart';
import 'package:kamra_01/features/shoot/shoot_screen.dart';
import 'package:kamra_01/features/shoot/street_scene.dart';
import 'package:kamra_01/features/shop/item_page.dart';
import 'package:kamra_01/features/shop/shop_screen.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/motion/haptics.dart';
import 'package:kamra_01/store/catalog.dart';
import 'package:kamra_01/store/roll.dart';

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

  /// Pages Home to card [card] and taps its button.
  Future<void> openCard(WidgetTester tester, int card) async {
    final home = tester.state<HomeScreenState>(find.byType(HomeScreen));
    final width = tester.getSize(find.byType(HomeScreen)).width;
    for (var i = 0; i < card; i++) {
      await tester.fling(
        find.byKey(HomeScreen.pagerKey),
        Offset(-width * 0.6, 0),
        900,
      );
      await settle(tester, 900);
    }
    expect(home.page.value, closeTo(card, 0.01));
    await tester.tap(find.byKey(ValueKey('explore-$card')));
    await settle(tester);
  }

  group('Home', () {
    testWidgets('has six cards; only the product cards show a price', (
      tester,
    ) async {
      await pumpHome(tester);
      expect(heroCards.length, 6);
      expect(find.text(kPrice), findsNWidgets(3));
      for (final card in heroCards) {
        expect(find.text(card.cta.toUpperCase()), findsWidgets);
      }
    });
  });

  group('Shoot', () {
    testWidgets('opens from its Home card, ready to shoot', (tester) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      expect(find.byType(ShootScreen), findsOneWidget);
      expect(find.byKey(ShootScreen.viewfinderKey), findsOneWidget);
      expect(find.byKey(ShootScreen.shutterKey), findsOneWidget);
      final shoot = tester.state<ShootScreenState>(find.byType(ShootScreen));
      expect(shoot.frame.lens, engine.lens.value);
      final f = shoot.frame;
      expect(Exposure.error(f.fNumber, f.shutter, f.iso).abs(), lessThan(0.2));
    });

    testWidgets('dials click through stops and change the exposure', (
      tester,
    ) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      final shoot = tester.state<ShootScreenState>(find.byType(ShootScreen));
      final played = <String>[];
      Haptics.onPlay = played.add;
      var clock = 0;
      Haptics.now = () => clock += 200;
      addTearDown(() {
        Haptics.onPlay = null;
        Haptics.now = () => DateTime.now().millisecondsSinceEpoch;
      });
      final before = shoot.frame.shutter;
      // The first few pixels are the gesture's slop; then 24 per stop.
      await tester.drag(
        find.byKey(const ValueKey('dial-shutter')),
        const Offset(kDragSlopDefault + 2 * 24 + 6, 0),
      );
      await tester.pump();
      // Two stops longer: 1/30 to 1/8.
      expect(
        shoot.frame.shutter,
        Exposure.shutters[Exposure.shutters.indexOf(before) + 2],
      );
      expect(shoot.frame.shutter, 1 / 8);
      expect(played.where((p) => p == 'tick').length, 2);
      final f = shoot.frame;
      expect(Exposure.error(f.fNumber, f.shutter, f.iso), closeTo(2.1, 0.2));
    });

    testWidgets('tapping a light focuses on it', (tester) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      final shoot = tester.state<ShootScreenState>(find.byType(ShootScreen));
      final vf = tester.getRect(find.byKey(ShootScreen.viewfinderKey));
      final out = Float32List(2);
      // The neon sign, ten metres away.
      StreetPainter.project(
        shoot.frame,
        Offset.zero & vf.size,
        -3.1,
        3.3,
        10,
        out,
        0,
      );
      await tester.tapAt(vf.topLeft + Offset(out[0], out[1]));
      await settle(tester, 700);
      expect(shoot.frame.focus, closeTo(10, 0.3));
    });

    testWidgets('the shutter puts the frame on the roll, settings and all', (
      tester,
    ) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      final shoot = tester.state<ShootScreenState>(find.byType(ShootScreen));
      final played = <String>[];
      Haptics.onPlay = played.add;
      addTearDown(() => Haptics.onPlay = null);
      await tester.tap(find.byKey(ShootScreen.shutterKey));
      await tester.pump();
      expect(played, contains('shutter'));
      expect(engine.roll.count, 1);
      final shot = engine.roll.shots.single;
      expect(shot.frame, 1);
      expect(shot.settings.fNumber, shoot.frame.fNumber);
      expect(shot.settings.lens, shoot.frame.lens);
      await settle(tester, 700);
      expect(find.text('ROLL'), findsWidgets);
    });

    testWidgets('a full roll stops the shutter until a new one goes in', (
      tester,
    ) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      const s = ShotSettings(
        lens: 1,
        fNumber: 2.8,
        shutter: 1 / 30,
        iso: 3200,
        focus: 4,
      );
      for (var i = 0; i < Roll.length; i++) {
        engine.roll.take(s);
      }
      await tester.pump();
      await tester.tap(find.byKey(ShootScreen.shutterKey));
      await tester.pump();
      expect(engine.roll.count, Roll.length);
      await tester.tap(find.byKey(const ValueKey('new-roll')));
      await tester.pump();
      expect(engine.roll.count, 0);
    });

    testWidgets('the running viewfinder repaints but rebuilds nothing', (
      tester,
    ) async {
      await pumpHome(tester);
      await openCard(tester, 3);
      final rebuilt = <String>[];
      debugOnRebuildDirtyWidget = (element, builtOnce) =>
          rebuilt.add('${element.widget.runtimeType}');
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      await settle(tester, 500);
      debugOnRebuildDirtyWidget = null;
      expect(rebuilt, isEmpty);
    });
  });

  group('Roll', () {
    testWidgets('empty, it says so', (tester) async {
      await pumpHome(tester);
      Navigator.of(tester.element(find.byType(HomeScreen))).push(RollRoute());
      await settle(tester, 600);
      expect(find.text('No frames yet.'), findsOneWidget);
    });

    testWidgets('frames are a contact sheet; a frame opens and develops', (
      tester,
    ) async {
      await pumpHome(tester);
      for (var i = 0; i < 3; i++) {
        engine.roll.take(
          ShotSettings(
            lens: 1,
            fNumber: 2.8,
            shutter: 1 / 30,
            iso: 3200,
            focus: 4,
            time: i.toDouble(),
          ),
        );
      }
      Navigator.of(tester.element(find.byType(HomeScreen))).push(RollRoute());
      await settle(tester, 600);
      expect(find.text('Contact sheet.'), findsOneWidget);
      for (var f = 1; f <= 3; f++) {
        expect(find.byKey(ValueKey('frame-$f')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('frame-3')));
      await settle(tester, 500);
      expect(find.byType(PhotoView), findsOneWidget);
      expect(engine.roll.shots[2].developed, isTrue);
      await settle(tester, 1800);
    });
  });

  group('Shop', () {
    testWidgets('lists everything, live; a lens goes in the bag and onto '
        'the camera', (tester) async {
      await pumpHome(tester);
      await openCard(tester, 4);
      expect(find.byType(ShopScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-kamra-01')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shop-lens-90')));
      await settle(tester, 600);
      expect(find.byType(ItemPage), findsOneWidget);
      expect(find.text('LENS 90 F/2.4'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('item-add')));
      await tester.pump();
      expect(engine.bag.lines.single.item.id, 'lens-90');
      expect(find.text('ADDED'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('item-fit')));
      await settle(tester, 900);
      expect(find.byType(ProductPage), findsOneWidget);
      // The swap plays as soon as the page has arrived.
      final page = tester.state<ProductPageState>(find.byType(ProductPage));
      expect(page.swap.running, isTrue);
      await settle(tester, 2000);
      expect(engine.lens.value, 2);
    });

    testWidgets('accessories turn when dragged', (tester) async {
      await pumpHome(tester);
      Navigator.of(tester.element(find.byType(HomeScreen)))
          .push(ItemRoute(itemById('flash')));
      await settle(tester, 600);
      final page = tester.state<ItemPageState>(find.byType(ItemPage));
      final yaw = page.spin.yaw;
      await tester.drag(find.byKey(ItemPage.spinKey), const Offset(120, 0));
      await settle(tester, 1500);
      expect(page.spin.yaw, isNot(closeTo(yaw, 0.1)));
    });
  });

  group('Menu', () {
    testWidgets('lists every section and opens one', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byKey(const ValueKey('menu-pill')));
      await settle(tester, 600);
      expect(find.byType(MenuScreen), findsOneWidget);
      for (final key in ['camera', 'shop', 'shoot', 'roll', 'how']) {
        expect(find.byKey(ValueKey('menu-$key')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('menu-how')));
      await settle(tester, 700);
      expect(find.byType(MenuScreen), findsNothing);
      expect(find.byType(HowScreen), findsOneWidget);
    });
  });

  group('How it is made', () {
    testWidgets('scrolling walks the passes; nothing rebuilds and the '
        'renderer is left as it was', (tester) async {
      await pumpHome(tester);
      await openCard(tester, 5);
      final how = tester.state<HowScreenState>(find.byType(HowScreen));
      final rebuilt = <String>[];
      debugOnRebuildDirtyWidget = (element, builtOnce) =>
          rebuilt.add('${element.widget.runtimeType}');
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final scrub = how.scrub;
      for (final p in [0.1, 0.3, 0.5, 0.7, 0.9]) {
        how.scroll.jumpTo(scrub.start + scrub.distance * p);
        await tester.pump();
        expect(scrub.progress.value, closeTo(p, 1e-6));
      }
      debugOnRebuildDirtyWidget = null;
      expect(rebuilt, isEmpty);
      expect(engine.renderer.lighting, 1);
      expect(engine.renderer.orderTint, 0);
      expect(kLenses, isNotEmpty);
    });
  });
}
