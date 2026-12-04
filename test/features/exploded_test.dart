import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/product/exploded_view.dart';
import 'package:kamra_01/features/product/product_page.dart';
import 'package:kamra_01/main.dart';

import '../helpers.dart';

void main() {
  late KamraEngine engine;

  Future<ProductPageState> openProduct(WidgetTester tester) async {
    usePhoneScreen(tester);
    engine = KamraEngine(wordmark: 'KAMRA', points: 1500);
    await tester.pumpWidget(KamraApp(engine: engine, skipBoot: true));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('explore-0')));
    for (var t = 0; t < 900; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    return tester.state<ProductPageState>(find.byType(ProductPage));
  }

  test('each caption owns a fifth of the scrub and they hand over cleanly', () {
    for (var i = 0; i < 5; i++) {
      // Fully on in the middle of its range, off in the middle of the others.
      for (var j = 0; j < 5; j++) {
        expect(
          ExplodedView.captionWeight(i, (j + 0.5) / 5),
          i == j ? 1 : 0,
          reason: 'caption $i at the middle of range $j',
        );
      }
    }
    // The first shows from the very start and the last to the very end.
    expect(ExplodedView.captionWeight(0, 0), 1);
    expect(ExplodedView.captionWeight(4, 1), 1);
    // At a boundary one fades out as the next fades in; never both strong.
    for (var p = 0.0; p <= 1; p += 0.001) {
      var strong = 0;
      for (var i = 0; i < 5; i++) {
        final w = ExplodedView.captionWeight(i, p);
        expect(w, inInclusiveRange(0.0, 1.0));
        if (w > 0.6) strong++;
      }
      expect(strong, lessThanOrEqualTo(1), reason: 'at $p');
    }
    expect(explodedCaptions.length, 5);
  });

  testWidgets('every part a caption names exists in the model', (tester) async {
    final engine = KamraEngine(wordmark: 'K', points: 10);
    final names = {for (final p in engine.model.parts) p.name};
    for (final c in explodedCaptions) {
      for (final part in c.parts) {
        expect(names, contains(part));
      }
    }
  });

  testWidgets('scrolling scrubs the lens apart, one to one, without '
      'rebuilding', (tester) async {
    final page = await openProduct(tester);
    final scrub = page.scrub;
    final size = tester.getSize(find.byType(ProductPage));
    expect(scrub.start.isFinite, isTrue);
    expect(scrub.distance, size.height * ExplodedView.scrubScreens);
    expect(scrub.progress.value, 0);

    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (e, _) =>
        rebuilt.add('${e.widget.runtimeType}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    for (final (progress, title) in [
      (0.1, 'Front element'),
      (0.3, 'Focus group'),
      (0.5, 'Nine-blade iris'),
      (0.7, 'Rear group'),
      (0.9, 'Sensor'),
      // ...and back up again.
      (0.5, 'Nine-blade iris'),
      (0.1, 'Front element'),
    ]) {
      page.scroll.jumpTo(scrub.start + scrub.distance * progress);
      await tester.pump();
      expect(scrub.progress.value, closeTo(progress, 1e-9));
      // Only this caption is on screen.
      for (final caption in explodedCaptions) {
        expect(
          find.text(caption.title).hitTestable(),
          caption.title == title ? findsOneWidget : findsNothing,
          reason: '${caption.title} at $progress',
        );
      }
      // The frame just drawn is the exploded camera at that progress.
      expect(engine.renderer.visibleTriangles, greaterThan(1000));
    }
    debugOnRebuildDirtyWidget = null;
    expect(rebuilt, isEmpty, reason: 'widgets rebuilt while scrubbing');

    // Past the end the section lets go.
    page.scroll.jumpTo(scrub.start + scrub.distance + 200);
    await tester.pump();
    expect(scrub.progress.value, 1);
    expect(tester.getTopLeft(find.text('02 / EXPLODED')).dy, lessThan(0));
  });
}
