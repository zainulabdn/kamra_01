import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/wordmark.dart';
import 'package:kamra_01/debug/hud.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/main.dart';

import '../helpers.dart';

void main() {
  test('FrameStats reports frames per second and average cost', () {
    final stats = FrameStats();
    // 60 frames, 1/60 s apart, each costing 3 ms.
    for (var i = 0; i < 60; i++) {
      stats.addFrame(i * 16667, 3000);
    }
    expect(stats.fps, closeTo(60, 0.1));
    expect(stats.frameMs, closeTo(3, 1e-9));
    // The window slides: after many 120 Hz frames the old ones are gone.
    for (var i = 0; i < 200; i++) {
      stats.addFrame(1000000 + i * 8333, 1500);
    }
    expect(stats.fps, closeTo(120, 0.5));
    expect(stats.frameMs, closeTo(1.5, 1e-9));
    stats.dispose();
  });

  testWidgets('long-pressing the wordmark shows and hides the HUD', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await tester.pump(const Duration(milliseconds: 100));
    const hud = ValueKey('hud');
    expect(find.byKey(hud), findsNothing);

    await tester.longPress(find.byType(Wordmark));
    await tester.pump();
    expect(engine.hudVisible.value, isTrue);
    expect(find.byKey(hud), findsOneWidget);
    // It sits clear of the wordmark, inside the screen.
    final box = tester.getRect(find.byKey(hud));
    final screen = tester.getRect(find.byType(MaterialApp));
    expect(
      screen.contains(box.topLeft) && screen.contains(box.bottomRight),
      isTrue,
    );
    expect(box.overlaps(tester.getRect(find.byType(Wordmark))), isFalse);
    await tester.pump(const Duration(milliseconds: 100));

    await tester.longPress(find.byType(Wordmark));
    await tester.pump();
    expect(find.byKey(hud), findsNothing);
  });
}
