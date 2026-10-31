import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/motion/reveal.dart';

Widget _frame(Widget child, {bool still = false}) => MediaQuery(
  data: MediaQueryData(size: const Size(400, 800), disableAnimations: still),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

void main() {
  test('span rescales and clamps', () {
    expect(span(0.5, 0, 1), 0.5);
    expect(span(0.25, 0.5, 1), 0);
    expect(span(0.75, 0.5, 1), 0.5);
    expect(span(2, 0.5, 1), 1);
  });

  test('Derived reads its sources each time and forwards listeners', () {
    final a = ValueNotifier(0.2), b = ValueNotifier(0.9);
    final both = Derived(Listenable.merge([a, b]), () => a.value * b.value);
    var heard = 0;
    void listener() => heard++;
    both.addListener(listener);
    expect(both.value, closeTo(0.18, 1e-9));
    a.value = 1;
    b.value = 0.5;
    expect(both.value, 0.5);
    expect(heard, 2);
    both.removeListener(listener);
    a.value = 0;
    expect(heard, 2);
  });

  group('LineReveal', () {
    testWidgets('breaks lines exactly where the Text breaks them', (
      tester,
    ) async {
      const words =
          'Each one is turning in real time. Tap one to pick it up, '
          'and turn it over with a finger.';
      final progress = ValueNotifier(0.5);
      await tester.pumpWidget(
        _frame(
          SizedBox(
            width: 220,
            child: LineReveal(
              progress: progress,
              child: const Text(words, style: KType.body),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(find.text(words));
      final lines = (TextPainter(
        text: const TextSpan(text: words, style: KType.body),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 220)).computeLineMetrics().length;
      expect(lines, greaterThan(2));
      expect(paragraph.size.width, lessThanOrEqualTo(220));
      final reveal = tester.renderObject<RenderLineReveal>(
        find.byType(LineReveal),
      );
      expect(reveal.lineCount, lines);
    });

    testWidgets('hard line breaks are lines of their own', (tester) async {
      await tester.pumpWidget(
        _frame(
          LineReveal(
            progress: ValueNotifier(0.5),
            child: const Text('Drawn from\nnothing, every\nframe.'),
          ),
        ),
      );
      expect(
        tester
            .renderObject<RenderLineReveal>(find.byType(LineReveal))
            .lineCount,
        3,
      );
    });

    testWidgets('paints nothing at 0, slots while rising, the Text at 1', (
      tester,
    ) async {
      final progress = ValueNotifier(0.0);
      await tester.pumpWidget(
        _frame(
          LineReveal(
            progress: progress,
            child: const Text('Three lenses,\none mount.'),
          ),
        ),
      );
      final reveal = tester.renderObject(find.byType(LineReveal));
      expect(reveal, paintsNothing);
      progress.value = 0.4;
      await tester.pump();
      expect(
        reveal,
        paints
          ..save()
          ..clipRect()
          ..paragraph(),
      );
      progress.value = 1;
      await tester.pump();
      expect(reveal, isNot(paints..clipRect()));
      expect(reveal, paints..paragraph());
      // The words were there for everyone else all along.
      expect(find.text('Three lenses,\none mount.'), findsOneWidget);
    });
  });

  group('Decode', () {
    testWidgets('types in from nothing and ends as the Text', (tester) async {
      final progress = ValueNotifier(0.0);
      await tester.pumpWidget(
        _frame(
          Decode(
            progress: progress,
            child: const Text('01 / CAMERA', style: KType.label),
          ),
        ),
      );
      final decode = tester.renderObject(find.byType(Decode));
      expect(decode, paintsNothing);
      progress.value = 0.5;
      await tester.pump();
      // Settled letters through a clip, racing ones drawn one by one.
      expect(
        decode,
        paints
          ..clipRect()
          ..paragraph()
          ..paragraph(),
      );
      progress.value = 1;
      await tester.pump();
      expect(decode, isNot(paints..clipRect()));
    });
  });

  group('OnSight', () {
    testWidgets('waits until it is scrolled into view, then arrives', (
      tester,
    ) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _frame(
          SizedBox(
            height: 800,
            child: SingleChildScrollView(
              controller: scroll,
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RevealText('At the top.', style: KType.body),
                  SizedBox(height: 1600),
                  RevealText(
                    'Further down.',
                    style: KType.body,
                    delay: Duration(milliseconds: 100),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final reveals = tester
          .renderObjectList<RenderLineReveal>(find.byType(LineReveal))
          .toList();
      // A ticker starts counting on its first frame.
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(reveals[0].t, 1, reason: 'on screen from the start');
      expect(reveals[1].t, 0, reason: 'not seen yet');

      scroll.jumpTo(1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(reveals[1].t, 0, reason: 'still in its delay');
      await tester.pump(const Duration(milliseconds: 300));
      expect(reveals[1].t, inExclusiveRange(0, 1));
      await tester.pump(const Duration(seconds: 1));
      expect(reveals[1].t, 1);
    });

    testWidgets('with reduced motion everything is simply there', (
      tester,
    ) async {
      await tester.pumpWidget(
        _frame(
          const Column(
            children: [
              RevealText('Words.', style: KType.body),
              DecodeText('LABEL', style: KType.label),
              RevealOnSight(child: SizedBox(width: 10, height: 10)),
            ],
          ),
          still: true,
        ),
      );
      expect(
        tester.renderObject<RenderLineReveal>(find.byType(LineReveal)).t,
        1,
      );
      expect(tester.renderObject<RenderDecode>(find.byType(Decode)).t, 1);
      expect(tester.renderObject<RenderRise>(find.byType(Rise)).t, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('Rise', () {
    testWidgets('needs a layer only while it is see-through', (tester) async {
      final progress = ValueNotifier(0.0);
      await tester.pumpWidget(
        _frame(
          Rise(
            progress: progress,
            child: const SizedBox(width: 50, height: 50),
          ),
        ),
      );
      final rise = tester.renderObject<RenderRise>(find.byType(Rise));
      expect(rise.alwaysNeedsCompositing, isFalse);
      progress.value = 0.3;
      await tester.pump();
      expect(rise.alwaysNeedsCompositing, isTrue);
      expect(rise.debugLayer, isA<OpacityLayer>());
      progress.value = 1;
      await tester.pump();
      expect(rise.alwaysNeedsCompositing, isFalse);
      expect(rise.debugLayer, isNull);
    });
  });

  group('RollText', () {
    testWidgets('holds the new value at once and rolls the pixels to it', (
      tester,
    ) async {
      Widget price(String text) => _frame(
        RollText(text, textKey: const ValueKey('price'), style: KType.mono),
      );
      await tester.pumpWidget(price(r'$1,890'));
      final roll = tester.renderObject(find.byType(RollText).first);
      expect(roll, isNot(paints..clipRect()));

      await tester.pumpWidget(price(r'$2,130'));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('price'))).data,
        r'$2,130',
      );
      await tester.pump(const Duration(milliseconds: 200));
      final rolling = tester.renderObject(
        find.descendant(
          of: find.byType(RollText),
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_Roll',
          ),
        ),
      );
      expect(rolling, paints..clipRect());
      await tester.pumpAndSettle();
      expect(rolling, isNot(paints..clipRect()));
    });

    testWidgets('with reduced motion it just changes', (tester) async {
      Widget price(String text) =>
          _frame(RollText(text, style: KType.mono), still: true);
      await tester.pumpWidget(price('01'));
      await tester.pumpWidget(price('02'));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text('02'), findsOneWidget);
    });
  });

  group('PressScale', () {
    testWidgets('sinks under a finger and springs back', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _frame(
          PressScale(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 120, height: 48),
            ),
          ),
        ),
      );
      final scale = tester.renderObject<RenderScaleBy>(find.byType(ScaleBy));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(scale.t, closeTo(-0.04, 0.001));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scale.t.abs(), lessThan(0.001));
      expect(taps, 1, reason: 'the button inside still gets its tap');
    });

    testWidgets('a drag that starts on it lets go', (tester) async {
      await tester.pumpWidget(
        _frame(
          const PressScale(
            child: ColoredBox(
              color: Color(0xFF000000),
              child: SizedBox(width: 120, height: 48),
            ),
          ),
        ),
      );
      final scale = tester.renderObject<RenderScaleBy>(find.byType(ScaleBy));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressScale)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(scale.t, closeTo(-0.04, 0.001));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(scale.t.abs(), lessThan(0.001));
      await gesture.up();
    });
  });

  testWidgets('PopOnRise pops when the value goes up, not down', (
    tester,
  ) async {
    final count = ValueNotifier(1.0);
    await tester.pumpWidget(
      _frame(
        PopOnRise(value: count, child: const SizedBox(width: 20, height: 20)),
      ),
    );
    final scale = tester.renderObject<RenderScaleBy>(find.byType(ScaleBy));
    count.value = 2;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(scale.t, greaterThan(0.1));
    await tester.pumpAndSettle();
    expect(scale.t.abs(), lessThan(0.001));
    count.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(scale.t.abs(), lessThan(0.001));
  });
}
