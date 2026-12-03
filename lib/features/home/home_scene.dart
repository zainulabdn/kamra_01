import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';
import '../scene_layout.dart';

/// Draws the product of each Home card that is on screen: the solid camera,
/// the lens on its own, and the point cloud. At most two are visible at
/// once, while the pager is between cards.
class HomeScenePainter extends CustomPainter {
  HomeScenePainter({
    required this.engine,
    required this.page,
    required this.time,
    this.insetTop = 0,
    this.bottomReserve = 0,
  }) : super(
         repaint: Listenable.merge([page, time, engine.hero, engine.heroOwner]),
       );

  final KamraEngine engine;
  final ValueListenable<double> page;

  /// Seconds this screen has been ticking; drives the lens card's sway.
  final ValueListenable<double> time;

  /// The safe area at the top, and the space at the bottom that belongs
  /// to the card text (see SceneLayout.home).
  final double insetTop, bottomReserve;

  final Placement _at = Placement();

  /// Middle of the lens along its axis while it is opened up a little.
  static const double _lensPivotZ = 46;

  @override
  void paint(Canvas canvas, Size size) {
    final p = page.value;
    final hero = engine.hero;
    final ownsHero = engine.heroOwner.value == KamraEngine.homeOwnsHero;
    for (var card = 0; card < 3; card++) {
      final d = card - p;
      if (d <= -1 || d >= 1) continue;
      SceneLayout.home(size, insetTop, bottomReserve, card, p, _at);
      switch (card) {
        case 0:
          if (!ownsHero) break;
          engine.renderer
            ..visible.setAll(0, engine.allParts)
            ..update(
              yaw: hero.yaw,
              pitch: hero.pitch,
              cx: _at.cx,
              cy: _at.cy,
              scale: _at.scale,
              pivotZ: Kamra01.pivotRest,
            )
            ..draw(canvas);
        case 1:
          // The lens alone, opened up slightly, swaying around a
          // three-quarter view so the glass inside catches the light.
          final t = time.value;
          engine.renderer
            ..visible.setAll(0, engine.lensParts)
            ..update(
              yaw: (34 + 20 * math.sin(t * 0.45)) * degrees,
              pitch: 13 * degrees,
              explode: 0.21 + 0.03 * math.sin(t * 0.7),
              cx: _at.cx,
              cy: _at.cy,
              scale: _at.scale,
              pivotX: Kamra01.lensX,
              pivotY: Kamra01.lensY,
              pivotZ: _lensPivotZ,
            )
            ..draw(canvas)
            ..visible.setAll(0, engine.allParts);
        case 2:
          if (!ownsHero) break;
          engine.cloud
            ..poseProduct(
              yaw: hero.yaw,
              pitch: hero.pitch,
              pivotZ: Kamra01.pivotRest,
            )
            ..project(
              cx: _at.cx,
              cy: _at.cy,
              scale: _at.scale,
              shape: engine.cloud.product,
            )
            ..draw(canvas, size: 1.15);
      }
    }
  }

  @override
  bool shouldRepaint(HomeScenePainter oldDelegate) =>
      oldDelegate.engine != engine ||
      oldDelegate.page != page ||
      oldDelegate.time != time ||
      oldDelegate.insetTop != insetTop ||
      oldDelegate.bottomReserve != bottomReserve;
}

/// The hairline under the cards: how far through the pager you are.
class PagerProgressPainter extends CustomPainter {
  PagerProgressPainter({required this.page, required this.pages})
    : super(repaint: page);

  final ValueListenable<double> page;
  final int pages;
  final Paint _track = Paint()..color = const Color(0xFF2E2E33);
  final Paint _fill = Paint()..color = const Color(0xFFEFEAE0);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawRect(Rect.fromLTWH(0, y - 0.5, size.width, 1), _track);
    final done = ((page.value + 1) / pages).clamp(0.0, 1.0);
    canvas.drawRect(Rect.fromLTWH(0, y - 0.5, size.width * done, 1), _fill);
  }

  @override
  bool shouldRepaint(PagerProgressPainter oldDelegate) =>
      oldDelegate.page != page || oldDelegate.pages != pages;
}
