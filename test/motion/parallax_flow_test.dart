import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/motion/parallax_flow.dart';

void main() {
  const speeds = [1.0, 1.5];
  const gaps = [10.0, 0.0];
  var builds = 0;

  Widget app(ValueNotifier<double> page) => Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox(
        width: 400,
        height: 600,
        child: Flow(
          delegate: ParallaxFlowDelegate(
            page: page,
            cards: 2,
            speeds: speeds,
            gaps: gaps,
            left: 20,
            bottom: 50,
          ),
          children: [
            for (var card = 0; card < 2; card++)
              for (var layer = 0; layer < 2; layer++)
                Builder(
                  builder: (context) {
                    builds++;
                    return ColoredBox(
                      key: ValueKey('c$card-l$layer'),
                      color: const Color(0xFF808080),
                      child: SizedBox(width: 100, height: layer == 0 ? 30 : 60),
                    );
                  },
                ),
          ],
        ),
      ),
    ),
  );

  Offset at(WidgetTester tester, int card, int layer) =>
      tester.getTopLeft(find.byKey(ValueKey('c$card-l$layer'))) -
      tester.getTopLeft(find.byType(Flow));

  testWidgets('stacks each card from the bottom up', (tester) async {
    final page = ValueNotifier(0.0);
    await tester.pumpWidget(app(page));
    // Bottom layer: 60 tall, bottom edge 50 above the bottom of the box.
    expect(at(tester, 0, 1), const Offset(20, 600 - 50 - 60));
    // The layer above: its own height and gap higher.
    expect(at(tester, 0, 0), const Offset(20, 600 - 50 - 60 - 10 - 30));
  });

  testWidgets('each layer travels at its own speed, without rebuilding', (
    tester,
  ) async {
    final page = ValueNotifier(0.0);
    await tester.pumpWidget(app(page));
    final before = builds;

    page.value = 0.25;
    await tester.pump();
    expect(at(tester, 0, 0).dx, closeTo(20 - 0.25 * 400 * 1.0, 1e-6));
    expect(at(tester, 0, 1).dx, closeTo(20 - 0.25 * 400 * 1.5, 1e-6));
    expect(at(tester, 1, 0).dx, closeTo(20 + 0.75 * 400 * 1.0, 1e-6));
    expect(at(tester, 1, 1).dx, closeTo(20 + 0.75 * 400 * 1.5, 1e-6));

    page.value = 1;
    await tester.pump();
    expect(at(tester, 1, 0), const Offset(20, 600 - 50 - 60 - 10 - 30));
    expect(builds, before, reason: 'moving the page must not rebuild');
  });

  testWidgets('cards that are a full page away cannot be tapped', (
    tester,
  ) async {
    final page = ValueNotifier(0.0);
    await tester.pumpWidget(app(page));
    expect(find.byKey(const ValueKey('c0-l1')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('c1-l1')).hitTestable(), findsNothing);
    page.value = 1;
    await tester.pump();
    expect(find.byKey(const ValueKey('c0-l1')).hitTestable(), findsNothing);
    expect(find.byKey(const ValueKey('c1-l1')).hitTestable(), findsOneWidget);
  });
}
