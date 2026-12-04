import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import '../../engine/lcd.dart';
import 'focus_scene.dart';

/// Writes an f-number the way a lens barrel shows it: "1.4", "2", "5.6".
void writeFNumber(LcdBuffer b, int stop) {
  final value = FocusFieldState.stops[stop];
  if (value == value.roundToDouble()) {
    b.addInt(value.round());
  } else {
    b.addFixed(value);
  }
}

/// The aperture ring, seen from above: a section of a large dial with the
/// eight full stops engraved on it, turning under a fixed amber index, and a
/// nine-blade iris that opens and closes with it.
class ApertureDialPainter extends CustomPainter {
  ApertureDialPainter(this.state) : super(repaint: state);

  final FocusFieldState state;

  /// Degrees of dial per full stop, and logical pixels of drag per stop.
  static const double degreesPerStop = 11;
  static double pixelsPerStop(double width) =>
      _radius(width) * degreesPerStop * math.pi / 180;
  static double _radius(double width) => width * 0.86;

  /// Radius of the iris graphic, and where its centre sits below the top.
  static const double irisRadius = 30, irisCentreY = 96;

  final LcdFont _font = LcdFont.of(13);
  final LcdBuffer _text = LcdBuffer(4);
  final Paint _line = Paint()
    ..color = KColors.hairline
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;
  final Paint _tick = Paint()
    ..color = KColors.paperDim
    ..strokeWidth = 1;
  final Paint _lit = Paint()..color = KColors.paper;
  final Paint _dim = Paint()..color = KColors.paperDim;
  final Paint _amber = Paint()..color = KColors.amber;
  final Paint _blade = Paint()..color = KColors.graphite;
  final Paint _bladeEdge = Paint()
    ..color = KColors.paperDim
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;
  final Paint _hole = Paint()..color = KColors.ink;
  final Path _path = Path();
  final Float32List _ticks = Float32List(4 * 22);
  Rect _arc = Rect.zero;
  Size _size = Size.zero;

  /// Opening of the iris as a fraction of its radius: wide open at f/1.4,
  /// and each stop down is a factor of root two, as on a real lens.
  static double opening(double fNumber) => 0.92 * 1.4 / fNumber;

  @override
  void paint(Canvas canvas, Size size) {
    final r = _radius(size.width);
    final cx = size.width / 2, cy = r + 22;
    if (size != _size) {
      _size = size;
      _arc = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    }
    const step = degreesPerStop * math.pi / 180;
    final stop = state.stop;

    // The dial edge, and a tick every third of a stop.
    canvas.drawArc(_arc, -math.pi / 2 - 0.62, 1.24, false, _line);
    var n = 0;
    for (var third = 0; third <= 21; third++) {
      final a = (third / 3 - stop) * step;
      if (a.abs() > 0.6) continue;
      final long = third % 3 == 0;
      final s = math.sin(a), c = math.cos(a);
      _ticks[n++] = cx + r * s;
      _ticks[n++] = cy - r * c;
      _ticks[n++] = cx + (r - (long ? 12 : 6)) * s;
      _ticks[n++] = cy - (r - (long ? 12 : 6)) * c;
    }
    // Unused slots collapse onto the last tick: nothing extra is drawn.
    for (; n < _ticks.length; n += 2) {
      _ticks[n] = _ticks[n - 2];
      _ticks[n + 1] = _ticks[n - 1];
    }
    canvas.drawRawPoints(PointMode.lines, _ticks, _tick);

    // The eight f-numbers, each turned to follow the dial.
    final nearest = stop.round();
    for (var i = 0; i < FocusFieldState.stops.length; i++) {
      final a = (i - stop) * step;
      if (a.abs() > 0.6) continue;
      _text.clear();
      writeFNumber(_text, i);
      final w = _font.measure(_text);
      canvas
        ..save()
        ..translate(cx + (r - 34) * math.sin(a), cy - (r - 34) * math.cos(a))
        ..rotate(a);
      _font.paint(canvas, -w / 2, -6.5, _text, i == nearest ? _lit : _dim);
      canvas.restore();
    }

    // The fixed index mark.
    canvas.drawRect(Rect.fromLTWH(cx - 0.75, 6, 1.5, 14), _amber);

    // The iris: nine blades around a nine-sided opening.
    const blades = 9;
    final open = opening(state.fNumber) * irisRadius;
    final twist = 0.5 - stop * 0.07;
    final iy = irisCentreY;
    _path.reset();
    for (var i = 0; i < blades; i++) {
      final a = twist + i * 2 * math.pi / blades;
      final x = cx + irisRadius * math.cos(a),
          y = iy + irisRadius * math.sin(a);
      if (i == 0) {
        _path.moveTo(x, y);
      } else {
        _path.lineTo(x, y);
      }
    }
    _path.close();
    canvas
      ..drawCircle(Offset(cx, iy), irisRadius + 5, _blade)
      ..drawCircle(Offset(cx, iy), irisRadius + 5, _bladeEdge);
    _path.reset();
    for (var i = 0; i < blades; i++) {
      final a = twist + i * 2 * math.pi / blades;
      final x = cx + open * math.cos(a), y = iy + open * math.sin(a);
      if (i == 0) {
        _path.moveTo(x, y);
      } else {
        _path.lineTo(x, y);
      }
    }
    _path.close();
    canvas.drawPath(_path, _hole);
    // Each blade's edge runs on from one side of the opening to the rim.
    _path.reset();
    for (var i = 0; i < blades; i++) {
      final a = twist + i * 2 * math.pi / blades;
      final b = twist + (i + 1) * 2 * math.pi / blades;
      final x0 = cx + open * math.cos(a), y0 = iy + open * math.sin(a);
      final x1 = cx + open * math.cos(b), y1 = iy + open * math.sin(b);
      var dx = x1 - x0, dy = y1 - y0;
      final len = math.sqrt(dx * dx + dy * dy) + 1e-9;
      dx /= len;
      dy /= len;
      // From the far corner of this side onward, until the rim.
      final px = x1 - cx, py = y1 - iy;
      final pd = px * dx + py * dy;
      final rim = irisRadius + 5;
      final t =
          -pd + math.sqrt(math.max(0, pd * pd - (open * open - rim * rim)));
      _path
        ..moveTo(x0, y0)
        ..lineTo(x1 + dx * t, y1 + dy * t);
    }
    canvas.drawPath(_path, _bladeEdge);
  }

  @override
  bool shouldRepaint(ApertureDialPainter oldDelegate) =>
      oldDelegate.state != state;
}
