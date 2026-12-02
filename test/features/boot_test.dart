import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/wordmark.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/boot/boot_screen.dart';
import 'package:kamra_01/features/boot/boot_sequence.dart';
import 'package:kamra_01/features/home/home_screen.dart';
import 'package:kamra_01/main.dart';

import '../helpers.dart';

void main() {
  final engine = KamraEngine(wordmark: 'KAMRA', points: 2000);

  test('the sequence forms the wordmark, then the camera, within 2.5 s', () {
    final boot = BootSequence(engine)..reset();
    final cloud = engine.cloud;
    double distanceTo(List<double> shape) {
      var sum = 0.0;
      for (var i = 0; i < cloud.position.length; i++) {
        sum += (cloud.position[i] - shape[i]).abs();
      }
      return sum / cloud.position.length;
    }

    expect(BootSequence.duration, lessThanOrEqualTo(2.5));
    expect(distanceTo(cloud.scatter), 0);
    while (boot.time < BootSequence.burstAt - 0.02) {
      boot.advance(1 / 60);
    }
    expect(distanceTo(cloud.wordmark), lessThan(1.5), reason: 'wordmark held');
    expect(boot.meshOpacity, 0);
    while (boot.time < BootSequence.fadeAt) {
      boot.advance(1 / 60);
    }
    expect(distanceTo(cloud.product), lessThan(2.5), reason: 'camera formed');
    while (!boot.done) {
      boot.advance(1 / 60);
    }
    expect(boot.meshOpacity, 1);
    expect(distanceTo(cloud.product), lessThan(0.6));

    // Same result when frames are long (30 fps) or uneven.
    boot.reset();
    while (!boot.done) {
      boot.advance(1 / 30);
    }
    expect(distanceTo(cloud.product), lessThan(0.8));
  });

  test('the sequence paints at every stage', () {
    final boot = BootSequence(engine)..reset();
    final layer = Paint();
    final alphas = [
      for (var i = 0; i <= 8; i++) Color.fromARGB(i * 31, 0, 0, 0),
    ];
    while (!boot.done) {
      boot.advance(0.1);
      final recorder = PictureRecorder();
      boot.paint(Canvas(recorder), const Size(390, 844), layer, alphas);
      recorder.endRecording().dispose();
    }
  });

  testWidgets('the app plays the boot, then lands on the camera', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(KamraApp(engine: engine));
    await tester.pump();
    expect(find.byType(BootScreen), findsOneWidget);
    final state = tester.state<BootScreenState>(find.byType(BootScreen));
    final builds = state.buildCount;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.sequence.time, closeTo(0.96, 0.05));
    expect(state.buildCount, builds, reason: 'boot frames must not rebuild');
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(BootScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    // Home picks the camera up in the pose the boot ended in (plus a frame
    // or two of its slow turn).
    expect(engine.hero.yaw, closeTo(BootSequence.yaw, 0.05));
    expect(engine.hero.pitch, closeTo(BootSequence.pitch, 1e-6));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(Wordmark), findsOneWidget);
  });

  testWidgets('a tap skips the boot', (tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(KamraApp(engine: engine));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byType(BootScreen));
    await tester.pump();
    expect(find.byType(BootScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
  });
}
