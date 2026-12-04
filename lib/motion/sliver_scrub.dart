// Scroll-scrubbing with a custom sliver.
//
// A normal sliver scrolls past. This one holds its child still, filling the
// screen, while the user scrolls a further [scrubDistance]; only then does
// it let go. How far through that distance the scroll is gets published as
// `progress`, straight from the scroll offset during layout. There is no
// animation in between, so it tracks the finger exactly, both ways.

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What a [SliverScrub] reports. Painters listen to [progress] through
/// `repaint:`.
class ScrubState {
  /// 0 when the section has just pinned, 1 when it is about to let go.
  final ValueNotifier<double> progress = ValueNotifier(0);

  /// Scroll offset at which the section pins, once it has been laid out.
  double start = double.infinity;

  /// How much scrolling the scrub lasts for.
  double distance = 1;

  void dispose() => progress.dispose();
}

class SliverScrub extends SingleChildRenderObjectWidget {
  const SliverScrub({
    super.key,
    required this.scrubDistance,
    required this.state,
    super.child,
  });

  /// Extra scrolling, in pixels, during which the child stays pinned.
  final double scrubDistance;
  final ScrubState state;

  @override
  RenderSliverScrub createRenderObject(BuildContext context) =>
      RenderSliverScrub(scrubDistance: scrubDistance, state: state);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverScrub renderObject,
  ) {
    renderObject
      ..scrubDistance = scrubDistance
      ..state = state;
  }
}

class RenderSliverScrub extends RenderSliver
    with RenderObjectWithChildMixin<RenderBox>, RenderSliverHelpers {
  RenderSliverScrub({required this._scrubDistance, required this._state});

  double _scrubDistance;
  double get scrubDistance => _scrubDistance;
  set scrubDistance(double value) {
    if (value == _scrubDistance) return;
    _scrubDistance = value;
    markNeedsLayout();
  }

  ScrubState _state;
  ScrubState get state => _state;
  set state(ScrubState value) {
    if (identical(value, _state)) return;
    _state = value;
    markNeedsLayout();
  }

  /// Top of the child relative to the first visible pixel of this sliver:
  /// 0 while pinned, negative once it has let go and is scrolling away.
  double _childTop = 0;

  @override
  void performLayout() {
    final viewport = constraints.viewportMainAxisExtent;
    final extent = viewport + _scrubDistance;
    child?.layout(
      constraints.asBoxConstraints(minExtent: viewport, maxExtent: viewport),
    );
    final scrolled = constraints.scrollOffset;
    _childTop = scrolled <= _scrubDistance ? 0 : _scrubDistance - scrolled;
    final painted = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: painted,
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      // The child is cut off at the top while it scrolls away.
      hasVisualOverflow: _childTop < 0 || painted < viewport,
    );
    _state
      ..distance = _scrubDistance
      ..start = constraints.precedingScrollExtent
      ..progress.value = _scrubDistance <= 0
          ? 0
          : math.min(1, math.max(0, scrolled / _scrubDistance));
  }

  @override
  double childMainAxisPosition(RenderBox child) => _childTop;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    transform.translateByDouble(0, _childTop, 0, 1);
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    final child = this.child;
    if (child == null) return false;
    return hitTestBoxChild(
      BoxHitTestResult.wrap(result),
      child,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || geometry!.paintExtent <= 0) return;
    context.paintChild(child, offset + Offset(0, _childTop));
  }
}
