import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../motion/reveal.dart';
import '../../store/catalog.dart';

/// The bar pinned to the bottom of the product page: the price, and a
/// button that turns into a tick when the camera goes in the bag.
class BuyBar extends StatelessWidget {
  const BuyBar({super.key, required this.added, required this.onAdd});

  /// Height of the bar, not counting the safe area under it.
  static const double height = 76;

  static const Key buttonKey = ValueKey('add-to-bag');

  /// 0 = "Add to bag", 1 = the tick.
  final Animation<double> added;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: height + bottom,
      padding: EdgeInsets.fromLTRB(KSpace.l, 0, KSpace.l, bottom),
      decoration: BoxDecoration(
        color: KColors.ink.withValues(alpha: 0.94),
        border: const Border(top: BorderSide(color: KColors.hairline)),
      ),
      child: Row(
        children: [
          // The price follows the lens fitted to the camera.
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: KamraScope.of(context).lens,
              builder: (context, lens, _) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Both roll over when another lens goes on.
                  RollText(
                    '${Brand.product} · ${kLenses[lens].focal}MM',
                    overflow: TextOverflow.ellipsis,
                    style: KType.label,
                  ),
                  const SizedBox(height: 2),
                  RollText(
                    formatPrice(cameraPrice(lens)),
                    textKey: const ValueKey('buy-price'),
                    style: KType.mono.copyWith(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: KSpace.s),
          Semantics(
            button: true,
            label: 'Add to bag',
            excludeSemantics: true,
            child: PressScale(
              child: GestureDetector(
                key: buttonKey,
                behavior: HitTestBehavior.opaque,
                onTap: onAdd,
                child: SizedBox(
                  width: 168,
                  height: 48,
                  child: CustomPaint(painter: _ButtonPainter(added)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The button: an amber pill reading ADD TO BAG that narrows to a circle
/// while its label fades, and a tick is drawn inside.
class _ButtonPainter extends CustomPainter {
  _ButtonPainter(this.added) : super(repaint: added) {
    _label = TextPainter(
      text: TextSpan(
        text: 'ADD TO BAG',
        style: KType.label.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: KColors.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  final Animation<double> added;
  late final TextPainter _label;
  final Paint _fill = Paint()..color = KColors.amber;
  final Paint _tick = Paint()
    ..color = KColors.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _fade = Paint();
  final Path _path = Path();
  final Float32List _points = Float32List(6);
  Offset _labelAt = Offset.zero;
  Size _size = Size.zero;
  static final List<Color> _alphas = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 255, 255, 255),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size != _size) {
      _size = size;
      _labelAt = Offset(
        (size.width - _label.width) / 2,
        (size.height - _label.height) / 2,
      );
    }
    final t = added.value.clamp(0.0, 1.0);
    // The pill narrows toward its right-hand end, where the tick appears.
    final width = lerpDouble(size.width, size.height, t)!;
    final left = size.width - width;
    final r = size.height / 2;
    _path
      ..reset()
      ..addRRect(
        RRect.fromLTRBR(left, 0, size.width, size.height, Radius.circular(r)),
      );
    canvas.drawPath(_path, _fill);

    final label = 1 - (t * 2.5).clamp(0.0, 1.0);
    if (label > 0) {
      // Fade the lettering as one piece.
      canvas.saveLayer(null, _fade..color = _alphas[(label * 32).round()]);
      _label.paint(canvas, _labelAt);
      canvas.restore();
    }
    final tick = ((t - 0.5) * 2).clamp(0.0, 1.0);
    if (tick > 0) {
      // Two strokes, drawn on in order: down to the corner, then up.
      final cx = size.width - r, cy = r;
      final first = (tick * 2).clamp(0.0, 1.0),
          second = (tick * 2 - 1).clamp(0.0, 1.0);
      _points[0] = cx - 8;
      _points[1] = cy;
      _points[2] = cx - 8 + 6 * first;
      _points[3] = cy + 6 * first;
      _points[4] = _points[2] + 11 * second;
      _points[5] = _points[3] - 12 * second;
      canvas.drawRawPoints(PointMode.polygon, _points, _tick);
    }
  }

  @override
  bool shouldRepaint(_ButtonPainter oldDelegate) => oldDelegate.added != added;
}

/// A handful of amber points flying from the button to the bag.
class FlyingPointsPainter extends CustomPainter {
  FlyingPointsPainter(this.flight) : super(repaint: flight) {
    final rng = math.Random(189);
    for (var i = 0; i < count; i++) {
      _delay[i] = rng.nextDouble() * 0.3;
      _bend[i * 2] = (rng.nextDouble() - 0.5) * 160;
      _bend[i * 2 + 1] = (rng.nextDouble() - 0.2) * 120;
    }
  }

  static const int count = 12;

  /// 0..1 over the flight.
  final Animation<double> flight;

  /// Where the points leave from and where they land, in this painter's
  /// coordinates. Set before the animation starts.
  Offset from = Offset.zero, to = Offset.zero;

  final Float32List _delay = Float32List(count);
  final Float32List _bend = Float32List(count * 2);
  final Float32List _points = Float32List(count * 2);
  final Paint _paint = Paint()
    ..color = KColors.amber
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final t = flight.value;
    if (t <= 0 || t >= 1) return;
    for (var i = 0; i < count; i++) {
      // Each point leaves a little later and eases along a bent path.
      var u = (t - _delay[i]) / (1 - 0.3);
      u = u < 0 ? 0 : (u > 1 ? 1 : u);
      final e = u * u * (3 - 2 * u);
      final mx = (from.dx + to.dx) / 2 + _bend[i * 2];
      final my = (from.dy + to.dy) / 2 + _bend[i * 2 + 1];
      final a = (1 - e) * (1 - e), b = 2 * e * (1 - e), c = e * e;
      // Parked points (not yet left, or arrived) sit off screen.
      final live = u > 0 && u < 1;
      _points[i * 2] = live ? a * from.dx + b * mx + c * to.dx : -1e5;
      _points[i * 2 + 1] = live ? a * from.dy + b * my + c * to.dy : -1e5;
    }
    canvas.drawRawPoints(PointMode.points, _points, _paint);
  }

  @override
  bool shouldRepaint(FlyingPointsPainter oldDelegate) =>
      oldDelegate.flight != flight;
}
