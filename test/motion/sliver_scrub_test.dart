import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/motion/sliver_scrub.dart';

void main() {
  const viewport = 600.0, before = 250.0, scrub = 900.0, after = 400.0;
  var builds = 0, taps = 0;

  Future<(ScrollController, ScrubState)> pump(WidgetTester tester) async {
    builds = 0;
    taps = 0;
    final controller = ScrollController();
    final state = ScrubState();
    addTearDown(controller.dispose);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: viewport,
            child: CustomScrollView(
              controller: controller,
              physics: const ClampingScrollPhysics(),
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: before)),
                SliverScrub(
                  scrubDistance: scrub,
                  state: state,
                  child: Builder(
                    builder: (context) {
                      builds++;
                      return GestureDetector(
                        key: const ValueKey('pinned'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                      );
                    },
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: after)),
              ],
            ),
          ),
        ),
      ),
    );
    return (controller, state);
  }

  /// Top of the pinned child, relative to the top of the viewport.
  double childTop(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('pinned'))).dy -
      tester.getTopLeft(find.byType(CustomScrollView)).dy;

  testWidgets('takes up one screen plus the scrub distance', (tester) async {
    final (controller, state) = await pump(tester);
    expect(
      controller.position.maxScrollExtent,
      before + viewport + scrub + after - viewport,
    );
    expect(state.start, before);
    expect(state.distance, scrub);
    expect(
      tester.getSize(find.byKey(const ValueKey('pinned'))).height,
      viewport,
    );
  });

  testWidgets('scrolls in, pins for the scrub, then scrolls away', (
    tester,
  ) async {
    final (controller, state) = await pump(tester);
    // Before it reaches the top it moves with the page.
    expect(childTop(tester), before);
    expect(state.progress.value, 0);
    controller.jumpTo(100);
    await tester.pump();
    expect(childTop(tester), before - 100);
    expect(state.progress.value, 0);

    // From the moment it reaches the top it stays put...
    for (final into in [0.0, 1.0, 225.0, 450.0, 899.0, 900.0]) {
      controller.jumpTo(before + into);
      await tester.pump();
      expect(childTop(tester), 0, reason: '$into px into the scrub');
      // ...and progress is exactly the fraction of the distance scrolled.
      expect(state.progress.value, into / scrub);
    }

    // Past the end it lets go and scrolls off, progress holding at 1.
    controller.jumpTo(before + scrub + 130);
    await tester.pump();
    expect(childTop(tester), -130);
    expect(state.progress.value, 1);
  });

  testWidgets('tracks the scroll one to one, both ways, with no lag', (
    tester,
  ) async {
    final (controller, state) = await pump(tester);
    controller.jumpTo(before);
    await tester.pump();
    final builtBefore = builds;
    final seen = <double>[];
    state.progress.addListener(() => seen.add(state.progress.value));

    // Drag up 300 px in 30 px steps, then back down 180 px.
    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(0, -20)); // absorb the touch slop
    await tester.pump();
    final base = controller.offset;
    var expected = base;
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      expected += 30;
      expect(controller.offset, expected);
      // The same frame already has the new progress: nothing trails behind.
      expect(state.progress.value, (expected - before) / scrub);
      expect(childTop(tester), 0);
    }
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      expected -= 30;
      expect(state.progress.value, (expected - before) / scrub);
    }
    await gesture.up();
    await tester.pump();
    // Equal steps of scroll gave equal steps of progress.
    for (var i = 1; i < 10; i++) {
      expect(seen[i] - seen[i - 1], closeTo(30 / scrub, 1e-12));
    }
    expect(builds, builtBefore, reason: 'scrubbing must not rebuild the child');
  });

  testWidgets('the pinned child takes touches where it is drawn', (
    tester,
  ) async {
    final (controller, _) = await pump(tester);
    final box = tester.getRect(find.byType(CustomScrollView));
    // Pinned: the whole viewport is the child.
    controller.jumpTo(before + 300);
    await tester.pump();
    await tester.tapAt(box.topLeft + const Offset(10, 10));
    await tester.tapAt(box.bottomLeft + const Offset(10, -10));
    expect(taps, 2);
    // Scrolled away by 200: its bottom 400 px are at the top of the screen.
    controller.jumpTo(before + scrub + 200);
    await tester.pump();
    await tester.tapAt(box.topLeft + const Offset(10, 390));
    expect(taps, 3);
    await tester.tapAt(box.topLeft + const Offset(10, 410));
    expect(taps, 3, reason: 'below the child is the next sliver');
    // Not yet arrived: the space above it belongs to the sliver before.
    controller.jumpTo(0);
    await tester.pump();
    await tester.tapAt(box.topLeft + const Offset(10, before - 10));
    expect(taps, 3);
    await tester.tapAt(box.topLeft + const Offset(10, before + 10));
    expect(taps, 4);
  });
}
