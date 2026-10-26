import 'package:flutter/material.dart';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../motion/sliver_scrub.dart';
import '../scene_layout.dart';
import 'exploded_view.dart';

/// How the product page's camera should be drawn this frame. The page owns
/// one of these and changes it; the painter only reads it.
class ProductSceneState {
  /// Home card the page was opened from.
  int card = 0;

  /// While true the camera travels between its Home place and its place on
  /// this page as the route animates; otherwise it fades with the page.
  bool glide = true;
}

/// Where the top of a scrub section's pinned child is on screen, given the
/// page scroll [offset]: it scrolls in, holds at 0 for the scrub, then
/// scrolls out. Infinite until the section has been laid out.
double scrubSectionTop(ScrubState scrub, double offset) {
  final d = offset - scrub.start;
  if (d < 0) return -d;
  return d <= scrub.distance ? 0 : scrub.distance - d;
}

/// Draws the product page's camera behind the scrolling content: solid, as
/// a point cloud, or a blend of the two (X-ray), wherever the scroll offset
/// and the route transition put it.
class ProductScenePainter extends CustomPainter {
  ProductScenePainter({
    required this.engine,
    required this.scroll,
    required this.transition,
    required this.state,
    required this.scrub,
    required this.exploded,
    this.insetTop = 0,
    this.bottomReserve = 0,
  }) : super(
         repaint: Listenable.merge([
           engine.hero,
           engine.xray,
           engine.wire,
           scroll,
           transition,
         ]),
       );

  final KamraEngine engine;
  final ScrollController scroll;
  final Animation<double> transition;
  final ProductSceneState state;

  /// The exploded-lens section further down the page, and how to draw it.
  final ScrubState scrub;
  final ExplodedView exploded;

  /// Where Home keeps its product (see SceneLayout.home): the camera
  /// glides from there.
  final double insetTop, bottomReserve;

  final Placement _from = Placement(), _to = Placement(), _at = Placement();
  final Paint _layer = Paint();
  static final List<Color> _alphas = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 255, 255, 255),
  ];

  // Wireframe lines: paper for most edges, amber for the amber parts.
  final Paint _paperLine = Paint()
    ..strokeWidth = 0.7
    ..isAntiAlias = false;
  final Paint _amberLine = Paint()
    ..strokeWidth = 0.9
    ..isAntiAlias = false;
  final Paint _glassLine = Paint()
    ..strokeWidth = 0.6
    ..isAntiAlias = false;
  static final List<Color> _glassLevels = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((70 * i / 32).round(), 0xA8, 0xD4, 0xEC),
  ];
  static final List<Color> _paperLevels = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((150 * i / 32).round(), 0xEF, 0xEA, 0xE0),
  ];
  static final List<Color> _amberLevels = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((235 * i / 32).round(), 0xFF, 0xB0, 0x00),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final offset = scroll.hasClients ? scroll.offset : 0.0;
    SceneLayout.productHero(size, offset, _to);
    var fade = 1.0;
    if (state.glide) {
      SceneLayout.home(
        size,
        insetTop,
        bottomReserve,
        state.card,
        state.card.toDouble(),
        _from,
      );
      _at.lerp(_from, _to, Curves.easeInOutCubic.transform(transition.value));
    } else {
      _at.set(_to);
      fade = transition.value;
    }
    // The exploded section brings its own view of the camera with it: it
    // scrolls in from below, holds still for the scrub, and scrolls away.
    final top = scrubSectionTop(scrub, offset);
    if (top < size.height && top > -size.height) {
      exploded.paint(canvas, size, scrub.progress.value, top);
    }

    // Nothing more to draw once the hero has scrolled off the top.
    if (_at.cy < -size.height * 0.4 || fade <= 0) return;

    final hero = engine.hero;
    final xray = engine.xray.value, wire = engine.wire.value;
    final solid = (1 - xray) * (1 - wire) * fade;
    if (solid > 0 || wire > 0) {
      final renderer = engine.renderer
        ..update(
          yaw: hero.yaw,
          pitch: hero.pitch,
          explode: hero.explode,
          cx: _at.cx,
          cy: _at.cy,
          scale: _at.scale,
          pivotZ: Kamra01.pivotRest,
        );
      if (solid > 0) {
        final layered = solid < 1;
        if (layered) {
          canvas.saveLayer(null, _layer..color = _alphas[(solid * 32).round()]);
        }
        renderer.draw(canvas);
        if (layered) canvas.restore();
      }
      if (wire > 0) {
        // The same projected vertices, as lines: every edge of a face that
        // looks at you.
        final level = (wire * fade * 32).round();
        engine.variant.wire
          ..update(renderer)
          ..draw(
            canvas,
            _paperLine..color = _paperLevels[level],
            _amberLine..color = _amberLevels[level],
            _glassLine..color = _glassLevels[level],
          );
      }
    }
    if (xray > 0) {
      engine.cloud
        ..poseProduct(
          yaw: hero.yaw,
          pitch: hero.pitch,
          explode: hero.explode,
          pivotZ: Kamra01.pivotRest,
        )
        ..project(
          cx: _at.cx,
          cy: _at.cy,
          scale: _at.scale,
          shape: engine.cloud.product,
        )
        ..draw(canvas, opacity: xray * fade, size: 1.15);
    }
  }

  @override
  bool shouldRepaint(ProductScenePainter oldDelegate) =>
      oldDelegate.engine != engine ||
      oldDelegate.scroll != scroll ||
      oldDelegate.transition != transition ||
      oldDelegate.state != state ||
      oldDelegate.scrub != scrub ||
      oldDelegate.exploded != exploded ||
      oldDelegate.insetTop != insetTop ||
      oldDelegate.bottomReserve != bottomReserve;
}
