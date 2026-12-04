import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/focus_field/aperture_dial.dart';
import 'package:kamra_01/features/focus_field/focus_field_section.dart';
import 'package:kamra_01/features/focus_field/focus_scene.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';
import 'package:kamra_01/motion/haptics.dart';

import '../helpers.dart';

void main() {
  group('scene', () {
    final scene = FocusScene();

    test('about 6,000 points on five planes at eight depths, far to near', () {
      expect(scene.pointCount, inInclusiveRange(5600, 6400));
      expect(scene.layers.length, 8);
      expect({for (final l in scene.layers) l.plane}, {0, 1, 2, 3, 4});
      for (var i = 1; i < scene.layers.length; i++) {
        expect(
          scene.layers[i].distance,
          lessThan(scene.layers[i - 1].distance),
        );
        expect(
          scene.layers[i].plane,
          greaterThanOrEqualTo(scene.layers[i - 1].plane),
        );
      }
    });

    test('is the same every time', () {
      final again = FocusScene();
      for (var i = 0; i < scene.layers.length; i++) {
        expect(again.layers[i].points, scene.layers[i].points);
      }
      expect(
        FocusScene(seed: 1).layers[0].points,
        isNot(scene.layers[0].points),
      );
    });

    test('prefix views are nested and just long enough', () {
      final layer = scene.layers[0];
      expect(layer.prefix(1).length, 2);
      expect(layer.prefix(layer.count).length, layer.count * 2);
      for (final n in [1, 2, 7, 33, 500, layer.count]) {
        final view = layer.prefix(n);
        expect(view.length, greaterThanOrEqualTo(n * 2));
        // Never more than about 5% (or one point) longer than asked for.
        expect(view.length ~/ 2, lessThanOrEqualTo((n * 1.06).ceil() + 1));
        // It is a window onto the layer's own buffer, not a copy.
        view[0] = n.toDouble();
        expect(layer.screen[0], n.toDouble());
      }
    });
  });

  group('optics', () {
    test('blur follows |1/distance - 1/focus| / f-number', () {
      double blur(double distance, double focus, double f) =>
          FocusScene.blurRadius(
            distance: distance,
            focusDioptres: 1 / focus,
            fNumber: f,
          );
      // In focus: as sharp as a point gets.
      expect(blur(3, 3, 1.4), FocusScene.sharpRadius);
      // One stop down (f-number x root 2... two stops = x2) halves it.
      expect(blur(1, 3, 2.8), closeTo(blur(1, 3, 1.4) / 2, 1e-9));
      expect(blur(1, 3, 5.6), closeTo(blur(1, 3, 1.4) / 4, 1e-9));
      // Equal steps in 1/distance blur equally, near or far of the focus.
      expect(
        blur(1 / (1 / 3 + 0.2), 3, 2),
        closeTo(blur(1 / (1 / 3 - 0.2), 3, 2), 1e-9),
      );
      // Proportional to the defocus.
      expect(
        blur(1 / (1 / 3 + 0.4), 3, 2),
        closeTo(2 * blur(1 / (1 / 3 + 0.2), 3, 2), 1e-9),
      );
      // Focused at infinity, the closest lights at f/1.4 are big discs.
      final widest = FocusScene.blurRadius(
        distance: 0.85,
        focusDioptres: 0,
        fNumber: 1.4,
      );
      expect(widest, inInclusiveRange(24, 36));
    });

    test('the light on screen stays the same as discs grow', () {
      // Light per layer = discs drawn x opacity x area. It must not depend
      // on the radius.
      double light(double radius) {
        final e = FocusScene.energy(radius, 1);
        return FocusScene.discFraction(e) *
            FocusScene.discOpacity(e) *
            radius *
            radius;
      }

      final reference = light(3);
      for (final r in [3.5, 5.0, 9.0, 16.0, 30.0]) {
        expect(light(r), closeTo(reference, reference * 1e-9), reason: '$r');
      }
      // Discs are never fainter than the floor: fewer are drawn instead.
      final faint = FocusScene.energy(30, 1);
      expect(FocusScene.discOpacity(faint), FocusScene.minDiscOpacity);
      expect(FocusScene.discFraction(faint), lessThan(0.05));
      // Sharp points are all drawn.
      final sharp = FocusScene.energy(FocusScene.sharpRadius, 1);
      expect(FocusScene.discFraction(sharp), 1);
      expect(FocusScene.discOpacity(sharp), closeTo(0.85, 1e-9));
    });

    test('near layers shift more than far ones when the view is dragged', () {
      final scene = FocusScene();
      for (var i = 1; i < scene.layers.length; i++) {
        expect(
          FocusScene.parallax(scene.layers[i].distance),
          greaterThan(FocusScene.parallax(scene.layers[i - 1].distance)),
        );
      }
    });

    test('the ring gives the eight full stops, the ruler runs to infinity', () {
      final state = FocusFieldState();
      const engraved = [1.4, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0, 16.0];
      expect(FocusFieldState.stops, engraved);
      for (var i = 0; i < 8; i++) {
        state.stop = i.toDouble();
        // Engraved values are rounded: the true series is 1.4 x root 2 ^ n.
        expect(state.fNumber, closeTo(engraved[i], engraved[i] * 0.03));
      }
      state.stop = 99;
      expect(state.stop, 7);
      state.focus = 0;
      expect(state.focusDistance, closeTo(FocusFieldState.nearest, 1e-9));
      state.focus = 0.5;
      expect(state.focusDistance, closeTo(1.4, 1e-9));
      state.focus = 1;
      expect(state.focusDistance, double.infinity);
      // Listeners hear changes, not repeats.
      var heard = 0;
      state.addListener(() => heard++);
      state.focus = 1;
      state.stop = 7;
      expect(heard, 0);
      state.setPan(5, -5);
      expect([state.panX, state.panY], [1, -1]);
      expect(heard, 1);
    });

    test('painting: what is in focus is sharp and complete, the rest is '
        'fewer, larger discs', () {
      final scene = FocusScene();
      final painter = FocusFieldPainter(scene);
      final state = FocusFieldState();
      void paint() {
        final recorder = PictureRecorder();
        painter.paint(Canvas(recorder), const Size(400, 520), state);
        recorder.endRecording().dispose();
      }

      // Focus on the "35" (3 m away) at f/1.4.
      state
        ..stop = 0
        ..focus = 1 - FocusFieldState.nearest / 3;
      paint();
      const digits = 4;
      expect(painter.lastRadius[digits], closeTo(FocusScene.sharpRadius, 1e-6));
      expect(painter.lastCount[digits], scene.layers[digits].count);
      for (final other in [0, 7]) {
        expect(painter.lastRadius[other], greaterThan(4));
        expect(
          painter.lastCount[other],
          lessThan(scene.layers[other].count ~/ 4),
        );
      }
      // Stopped down to f/16 everything is close to sharp and all there.
      final wide = [...painter.lastRadius];
      state.stop = 7;
      paint();
      for (var l = 0; l < 8; l++) {
        expect(painter.lastRadius[l], lessThanOrEqualTo(wide[l]));
        expect(painter.lastRadius[l], lessThan(3.6));
      }
      expect(painter.lastCount[0], scene.layers[0].count);
    });
  });

  group('in the product page', () {
    late KamraEngine engine;

    Future<FocusFieldSectionState> openFocus(WidgetTester tester) async {
      usePhoneScreen(tester);
      engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
      await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('explore-0')));
      for (var t = 0; t < 900; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final page = tester.state<ProductPageState>(find.byType(ProductPage));
      final height = tester.getSize(find.byType(ProductPage)).height;
      page.scroll.jumpTo(page.scrub.start + page.scrub.distance + height);
      await tester.pump();
      return tester.state<FocusFieldSectionState>(
        find.byType(FocusFieldSection),
      );
    }

    ScrollController scrollOf(WidgetTester tester) =>
        tester.state<ProductPageState>(find.byType(ProductPage)).scroll;

    testWidgets('the section fills the screen below the top bar', (
      tester,
    ) async {
      await openFocus(tester);
      final screen = tester.getRect(find.byType(ProductPage));
      expect(
        tester.getRect(find.byType(FocusFieldSection)),
        rectMoreOrLessEquals(screen, epsilon: 0.01),
      );
      // The heading is clear of the back button and the bag.
      final heading = tester.getRect(find.text('03 / FOCUS'));
      expect(
        heading.top,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('back'))).bottom,
        ),
      );
      // The dial is fully on screen.
      expect(
        tester.getRect(find.byKey(FocusFieldSection.dialKey)).bottom,
        lessThan(screen.bottom),
      );
    });

    testWidgets('turning the ring changes the aperture, clicks at every stop '
        'and settles on one', (tester) async {
      final focus = await openFocus(tester);
      final played = <String>[];
      var clock = 5000;
      Haptics.now = () => clock;
      Haptics.onPlay = played.add;
      addTearDown(() {
        Haptics.onPlay = null;
        Haptics.now = () => DateTime.now().millisecondsSinceEpoch;
      });
      final dial = find.byKey(FocusFieldSection.dialKey);
      final perStop = ApertureDialPainter.pixelsPerStop(
        tester.getSize(dial).width,
      );
      final offset = scrollOf(tester).offset;
      expect(focus.state.stop, 0);

      final rebuilt = <String>[];
      debugOnRebuildDirtyWidget = (e, _) =>
          rebuilt.add('${e.widget.runtimeType}');
      addTearDown(() => debugOnRebuildDirtyWidget = null);

      final gesture = await tester.startGesture(tester.getCenter(dial));
      await gesture.moveBy(const Offset(-30, 0)); // start the drag
      await tester.pump();
      final start = focus.state.stop;
      // Three and a bit stops to the left, slowly enough for every click.
      for (var i = 0; i < 33; i++) {
        clock += 100;
        await gesture.moveBy(Offset(-perStop / 10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(focus.state.stop, closeTo(start + 3.3, 1e-6));
      expect(played.where((k) => k == 'tick').length, 3);
      expect(rebuilt, isEmpty, reason: 'turning the ring must not rebuild');
      debugOnRebuildDirtyWidget = null;

      // Let go between stops: it eases into the nearest one.
      await gesture.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final stop = focus.state.stop;
      expect(stop, stop.roundToDouble());
      expect(stop, (start + 3.3).roundToDouble());
      expect(scrollOf(tester).offset, offset, reason: 'the page stayed put');
      expect(
        tester.getSemantics(dial),
        matchesSemantics(
          label: 'Aperture',
          value: 'f ${FocusFieldState.stops[stop.round()]}',
          increasedValue: 'f ${FocusFieldState.stops[stop.round() + 1]}',
          decreasedValue: 'f ${FocusFieldState.stops[stop.round() - 1]}',
          isSlider: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
          hasScrollLeftAction: true,
          hasScrollRightAction: true,
        ),
      );
    });

    testWidgets('the ruler changes focus without scrolling the page', (
      tester,
    ) async {
      final focus = await openFocus(tester);
      final ruler = find.byKey(FocusFieldSection.rulerKey);
      final offset = scrollOf(tester).offset;
      final before = focus.state.focus;
      // Up is further away.
      await tester.drag(ruler, const Offset(0, -80));
      await tester.pump();
      expect(focus.state.focus, greaterThan(before));
      expect(scrollOf(tester).offset, offset);
      await tester.drag(ruler, const Offset(0, 5000));
      await tester.pump();
      expect(focus.state.focus, 0);
      expect(focus.state.focusDistance, closeTo(0.7, 1e-9));
      await tester.drag(ruler, const Offset(0, -5000));
      await tester.pump();
      expect(focus.state.focus, 1);
      expect(scrollOf(tester).offset, offset);
    });

    testWidgets(
      'dragging the scene looks around; vertical drags still scroll',
      (tester) async {
        final focus = await openFocus(tester);
        final scene = find.byKey(FocusFieldSection.sceneKey);
        final offset = scrollOf(tester).offset;
        await tester.drag(scene, const Offset(-90, 0));
        await tester.pump();
        expect(focus.state.panX, lessThan(-0.3));
        expect(scrollOf(tester).offset, offset);
        final pan = focus.state.panX;
        await tester.drag(scene, const Offset(0, 120));
        await tester.pump();
        expect(scrollOf(tester).offset, lessThan(offset));
        expect(focus.state.panX, pan);
      },
    );

    testWidgets('screen-reader actions step the aperture and the focus', (
      tester,
    ) async {
      final focus = await openFocus(tester);
      final handle = tester.ensureSemantics();
      await tester.pump();
      tester.semantics.performAction(
        find.semantics.byLabel('Aperture'),
        SemanticsAction.increase,
      );
      await tester.pump();
      expect(focus.state.stop, 1);
      tester.semantics.performAction(
        find.semantics.byLabel('Aperture'),
        SemanticsAction.decrease,
      );
      await tester.pump();
      expect(focus.state.stop, 0);
      final before = focus.state.focus;
      tester.semantics.performAction(
        find.semantics.byLabel('Focus distance'),
        SemanticsAction.increase,
      );
      await tester.pump();
      expect(focus.state.focus, closeTo(before + 0.1, 1e-9));
      handle.dispose();
    });
  });
}
