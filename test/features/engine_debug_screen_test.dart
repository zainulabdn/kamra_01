import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/features/debug_engine/engine_debug_screen.dart';
import 'package:kamra_01/main.dart';

import '../helpers.dart';

void main() {
  final scene = find.byKey(EngineDebugScreen.sceneKey);

  // One engine for the whole file: building the model and cloud is the
  // slow part and the tests do not change it.
  final engine = KamraEngine(wordmark: 'KAMRA', points: 1500);

  Future<EngineDebugScreenState> pumpApp(WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(
      KamraApp(engine: engine, skipBoot: true, home: const EngineDebugScreen()),
    );
    await tester.pump();
    return tester.state<EngineDebugScreenState>(find.byType(EngineDebugScreen));
  }

  testWidgets('turns on its own without rebuilding any widget', (tester) async {
    final state = await pumpApp(tester);
    final builds = state.buildCount;
    final yaw = state.pose.yaw;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.pose.yaw, greaterThan(yaw + 0.4));
    expect(state.buildCount, builds, reason: 'frames must not call setState');
    expect(state.renderer.visibleTriangles, greaterThan(1000));
  });

  testWidgets(
    'drag rotates, pitch is clamped, auto-turn waits for the finger',
    (tester) async {
      final state = await pumpApp(tester);
      final gesture = await tester.startGesture(tester.getCenter(scene));
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(const Offset(40, 0)); // past the touch slop
      await tester.pump(const Duration(milliseconds: 16));
      final yaw = state.pose.yaw, pitch = state.pose.pitch;

      await gesture.moveBy(const Offset(100, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.pose.yaw, closeTo(yaw + 1.0, 1e-6));
      expect(state.pose.pitch, pitch);

      // Held still: the camera stays where the finger left it.
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.pose.yaw, closeTo(yaw + 1.0, 1e-6));

      await gesture.moveBy(const Offset(0, 900));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.pose.pitch, closeTo(40 * degrees, 1e-6));
      await gesture.moveBy(const Offset(0, -2000));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.pose.pitch, closeTo(-40 * degrees, 1e-6));

      await gesture.up();
      final released = state.pose.yaw;
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.pose.yaw, greaterThan(released));
    },
  );

  testWidgets('double-tap explodes and reassembles', (tester) async {
    final state = await pumpApp(tester);
    Future<void> doubleTap() async {
      await tester.tap(scene);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(scene);
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    expect(state.pose.explode, 0);
    await doubleTap();
    expect(state.pose.explode, greaterThan(0.99));
    await doubleTap();
    expect(state.pose.explode, lessThan(0.01));
  });

  testWidgets('stops ticking while the app is in the background', (
    tester,
  ) async {
    final state = await pumpApp(tester);
    await tester.pump(const Duration(milliseconds: 100));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final yaw = state.pose.yaw;
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.pose.yaw, yaw);
    expect(tester.binding.hasScheduledFrame, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    expect(state.pose.yaw, greaterThan(yaw));
    // No jump from the time spent in the background.
    expect(state.pose.yaw, lessThan(yaw + 0.3));
  });
}
