// Parallax without rebuilding anything.
//
// A FlowDelegate decides where each child is painted. This one is given the
// pager position as a Listenable through `repaint:`, so while the user swipes
// Flutter only repaints: no widget is rebuilt and nothing is laid out again.
// Each card is a stack of layers, and each layer travels at its own speed.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class ParallaxFlowDelegate extends FlowDelegate {
  ParallaxFlowDelegate({
    required this.page,
    required this.cards,
    required this.speeds,
    required this.gaps,
    required this.left,
    required this.bottom,
  }) : assert(speeds.length == gaps.length),
       _transforms = [
         for (var i = 0; i < cards * speeds.length; i++) Matrix4.identity(),
       ],
       super(repaint: page);

  /// Pager position: 0 = first card, 1 = second, fractions in between.
  final ValueListenable<double> page;
  final int cards;

  /// One per layer, top to bottom: screen widths travelled per page.
  /// 1 keeps pace with the page; larger numbers feel nearer.
  final List<double> speeds;

  /// Space below each layer.
  final List<double> gaps;

  /// Left padding, and distance from the bottom edge to the block's bottom.
  final double left, bottom;

  // One matrix per child, reused every frame. Flow keeps the matrix it is
  // given for hit testing, so the children cannot share one.
  final List<Matrix4> _transforms;

  int get _layers => speeds.length;

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth - 2 * left);

  @override
  void paintChildren(FlowPaintingContext context) {
    final width = context.size.width;
    final p = page.value;
    for (var card = 0; card < cards; card++) {
      final d = card - p;
      if (d <= -1 || d >= 1) continue; // off screen: not painted, not tappable
      final away = d < 0 ? -d : d;
      final opacity = away > 0.7 ? 0.0 : 1 - away / 0.7;
      // The block is anchored to the bottom, so the last layer sits in the
      // same place on every card however tall the layers above it are.
      var y = context.size.height - bottom;
      for (var layer = _layers - 1; layer >= 0; layer--) {
        final i = card * _layers + layer;
        y -= context.getChildSize(i)!.height + gaps[layer];
        context.paintChild(
          i,
          transform: _transforms[i]
            ..setTranslationRaw(left + d * width * speeds[layer], y, 0),
          opacity: opacity,
        );
      }
    }
  }

  @override
  bool shouldRepaint(ParallaxFlowDelegate oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.cards != cards ||
      oldDelegate.left != left ||
      oldDelegate.bottom != bottom ||
      !listEquals(oldDelegate.speeds, speeds) ||
      !listEquals(oldDelegate.gaps, gaps);
}
