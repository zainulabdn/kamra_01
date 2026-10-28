import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';
import '../../store/catalog.dart';
import '../shoot/street_scene.dart';
import '../scene_layout.dart';

/// Draws the picture of each Home card that is on screen: the solid camera,
/// the lens on its own, the point cloud, a live viewfinder, the lens
/// line-up and the camera as a wireframe. At most two are visible at once,
/// while the pager is between cards.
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
  late final StreetPainter _street = StreetPainter(kStreet);
  final LiveFrame _finder = LiveFrame()
    ..fNumber = 1.4
    ..shutter = 1 / 60
    ..iso = 1600;
  final Paint _corner = Paint()
    ..color = const Color(0xB3EFEAE0)
    ..strokeWidth = 1.2
    ..style = PaintingStyle.stroke;
  final Paint _frameLine = Paint()
    ..color = const Color(0xFF2E2E33)
    ..style = PaintingStyle.stroke;
  final Paint _paper = Paint()
    ..color = const Color(0x8CEFEAE0)
    ..strokeWidth = 0.7
    ..isAntiAlias = false;
  final Paint _amber = Paint()
    ..color = const Color(0xEBFFB000)
    ..strokeWidth = 0.9
    ..isAntiAlias = false;
  final Paint _glass = Paint()
    ..color = const Color(0x46A8D4EC)
    ..strokeWidth = 0.6
    ..isAntiAlias = false;
  final Path _path = Path();

  /// Middle of the lens along its axis while it is opened up a little.
  static const double _lensPivotZ = 46;

  @override
  void paint(Canvas canvas, Size size) {
    final p = page.value;
    final hero = engine.hero;
    final ownsHero = engine.heroOwner.value == KamraEngine.homeOwnsHero;
    for (var card = 0; card < 6; card++) {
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
          // The lens alone (the 35 the card talks about), opened up
          // slightly, swaying around a three-quarter view so the glass
          // inside catches the light.
          final t = time.value;
          final kit = engine.kit;
          kit.renderer
            ..visible.setAll(0, kit.lensParts)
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
            ..visible.setAll(0, kit.allParts);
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
        case 3:
          _viewfinder(canvas, time.value);
        case 4:
          _lineUp(canvas, size, time.value);
        case 5:
          _wire(canvas, time.value);
      }
    }
  }

  /// Card 4: a live viewfinder on the street, slowly drifting and pulling
  /// focus from the string of lights to the far end of the road and back.
  void _viewfinder(Canvas canvas, double t) {
    final h = 116 * _at.scale, w = h * 2 / 3;
    final rect = Rect.fromCenter(
      center: Offset(_at.cx, _at.cy),
      width: w,
      height: h,
    );
    final pull = 0.5 - 0.5 * math.cos(t * 0.5);
    _finder
      ..lens = engine.lens.value
      ..fNumber = kLenses[engine.lens.value].fNumber
      ..panX = 0.06 * math.sin(t * 0.21)
      ..panY = 0.03 * math.sin(t * 0.17)
      // In dioptres, from 1.3 m out to 40 m.
      ..focus = 1 / (1 / 1.3 + (1 / 40 - 1 / 1.3) * pull)
      ..time = t
      ..seed = (t * 30).floor();
    _street.paint(canvas, rect, _finder);
    canvas.drawRect(rect, _frameLine);
    final r = rect.deflate(8);
    const arm = 12.0;
    _path
      ..reset()
      ..moveTo(r.left, r.top + arm)
      ..lineTo(r.left, r.top)
      ..lineTo(r.left + arm, r.top)
      ..moveTo(r.right - arm, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + arm)
      ..moveTo(r.right, r.bottom - arm)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.right - arm, r.bottom)
      ..moveTo(r.left + arm, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - arm);
    canvas.drawPath(_path, _corner);
  }

  /// Card 5: the three lenses side by side, at their real sizes.
  void _lineUp(Canvas canvas, Size size, double t) {
    // Shortest at the back, longest in front, stepping down the screen.
    final slot = math.min(size.width * 0.29, 64 * _at.scale);
    final scale = slot / 76;
    for (var i = 0; i < kLensItems.length; i++) {
      final x = _at.cx + (i - 1) * slot * 1.02;
      final y = _at.cy + (i - 1) * slot * 0.34;
      engine.art.paint(
        canvas,
        Rect.fromCenter(center: Offset(x, y), width: slot, height: slot),
        kLensItems[i],
        yaw: (-24 + 8 * math.sin(t * 0.4 + i)) * degrees,
        pitch: 12 * degrees,
        scale: scale,
      );
    }
  }

  /// Card 6: the camera as its edges, turning.
  void _wire(Canvas canvas, double t) {
    final renderer = engine.renderer
      ..update(
        yaw: (28 + t * 14) * degrees,
        pitch: 12 * degrees,
        cx: _at.cx,
        cy: _at.cy,
        scale: _at.scale,
        pivotZ: Kamra01.pivotRest,
      );
    engine.variant.wire
      ..update(renderer)
      ..draw(canvas, _paper, _amber, _glass);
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
