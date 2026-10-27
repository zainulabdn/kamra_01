// The scene the camera points at in Shoot mode: a street at night, made of
// points of light at known distances, some of them moving. It is generated
// from a seed, so it is the same every time, and drawn by optics rather than
// by pictures:
//
// * Depth of field: each light becomes a disc whose size follows the thin
//   lens formula for the lens, aperture and focus distance.
// * Motion blur: a moving light is drawn as a streak as long as the
//   distance it covers while the shutter is open.
// * Exposure: aperture, shutter and ISO against the brightness of the
//   street decide how bright everything comes out; ISO also adds grain.
//
// A photo is just the settings it was taken with (ShotSettings), so the
// roll can redraw any frame at any size, at any time.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../engine/camera_model.dart';
import '../../engine/lcd.dart';
import '../../store/shot.dart';

export '../../store/shot.dart';

/// Light colours, as indices into [streetColors].
abstract final class Glow {
  static const int warm = 0, amber = 1, red = 2, cool = 3, green = 4;

  /// Lamp light reflected in the wet road: the same warm, dimmer.
  static const int puddle = 5;
}

const List<int> streetColors = [
  0xFFFFD9A0, // sodium-warm lamps and windows
  0xFFFFB000, // the neon sign
  0xFFFF5442, // tail lights, stop lights
  0xFFDDE8FF, // head lights, cool windows, stars
  0xFF63E3A0, // the green of the traffic light and the OPEN sign
  0xFF7A5A34, // reflections in the wet road
];

/// One distance in the street and the lights at it.
class StreetLayer {
  StreetLayer(this.depth);

  final double depth;

  /// Still lights, per colour: x, y pairs in metres (shuffled, so any
  /// prefix is a fair sample).
  final List<List<double>> build = [for (final _ in streetColors) <double>[]];
  late final List<Float32List> still;

  /// Moving lights: x0, y, speed (m/s along x), colour, per light.
  final List<double> moverBuild = [];
  late final Float32List movers;

  /// Horizontal span the movers loop over, in metres.
  double span = 40;

  void freeze(math.Random rng) {
    still = [];
    for (final list in build) {
      // Shuffle pairs.
      for (var i = list.length ~/ 2 - 1; i > 0; i--) {
        final j = rng.nextInt(i + 1);
        final x = list[i * 2], y = list[i * 2 + 1];
        list[i * 2] = list[j * 2];
        list[i * 2 + 1] = list[j * 2 + 1];
        list[j * 2] = x;
        list[j * 2 + 1] = y;
      }
      still.add(Float32List.fromList(list));
    }
    movers = Float32List.fromList(moverBuild);
  }
}

/// The street, built once the first time Shoot mode or the roll needs it.
final StreetScene kStreet = StreetScene();

class StreetScene {
  StreetScene({int seed = 24}) {
    final rng = math.Random(seed);
    final byDepth = <double, StreetLayer>{};
    StreetLayer at(double d) => byDepth.putIfAbsent(d, () => StreetLayer(d));
    void blob(double d, double x, double y, int colour, int n, double r) {
      final layer = at(d);
      for (var i = 0; i < n; i++) {
        final a = rng.nextDouble() * math.pi * 2,
            k = math.sqrt(rng.nextDouble());
        layer.build[colour]
          ..add(x + math.cos(a) * r * k)
          ..add(y + math.sin(a) * r * k);
      }
    }

    // Camera at eye height: the road is 1.5 m below, looking down it.
    const ground = -1.5;

    // Street lamps down both sides, and their reflections in the wet road:
    // a short vertical smear below the mirror image of each lamp.
    for (final d in const [5.0, 8.0, 12.0, 18.0, 27.0, 40.0, 60.0]) {
      for (final side in const [-1.0, 1.0]) {
        blob(d, side * 3.6, 2.6, Glow.warm, 14, 0.14);
        final mirror = 2 * ground - 2.6;
        for (var k = 0; k < 7; k++) {
          blob(d, side * 3.6, mirror + k * 0.16, Glow.puddle, 2, 0.08);
        }
      }
    }
    // Shop windows at street level: big warm panes of light.
    for (final d in const [6.0, 9.0, 14.0, 21.0, 31.0, 46.0]) {
      for (final side in const [-1.0, 1.0]) {
        if (rng.nextDouble() < 0.25) continue;
        final colour = rng.nextDouble() < 0.75 ? Glow.warm : Glow.cool;
        for (var gx = 0; gx < 5; gx++) {
          for (var gy = 0; gy < 3; gy++) {
            blob(
              d,
              side * (4.4 + gx * 0.28),
              -0.9 + gy * 0.45,
              colour,
              1,
              0.05,
            );
          }
        }
      }
    }
    // Windows on the floors above, more of them further away.
    for (final d in const [10.0, 15.0, 22.0, 32.0, 50.0, 80.0]) {
      for (final side in const [-1.0, 1.0]) {
        for (var floor = 0; floor < 8; floor++) {
          for (var col = 0; col < 3; col++) {
            if (rng.nextDouble() < 0.45) continue;
            final colour = rng.nextDouble() < 0.7 ? Glow.warm : Glow.cool;
            final x = side * (5.2 + col * 1.4);
            final y = 3.4 + floor * 2.8;
            blob(d, x, y, colour, 3, 0.22);
          }
        }
      }
    }
    // The skyline far behind, and a few stars above it.
    for (var i = 0; i < 220; i++) {
      final x = (rng.nextDouble() - 0.5) * 300;
      final y = 6 + rng.nextDouble() * 34 * rng.nextDouble();
      at(150).build[rng.nextDouble() < 0.75 ? Glow.warm : Glow.cool]
        ..add(x)
        ..add(y);
    }
    for (var i = 0; i < 90; i++) {
      at(1000).build[Glow.cool]
        ..add((rng.nextDouble() - 0.5) * 2400)
        ..add(160 + rng.nextDouble() * 900);
    }
    // A traffic light.
    blob(9, 2.7, 2.3, Glow.red, 6, 0.07);
    blob(9, 2.7, 1.95, Glow.green, 9, 0.08);
    // Two signs in points: the wordmark in amber neon on the left, a small
    // green OPEN on the right.
    _sign(at(10), rng, 'KAMRA', Glow.amber, x: -3.1, y: 3.3, width: 2.6);
    _sign(at(7), rng, 'OPEN', Glow.green, x: 3.25, y: 0.75, width: 0.95);
    // A string of lights just in front of the lens, sagging across the top.
    for (var i = 0; i < 26; i++) {
      final u = i / 25;
      final x = -1.6 + 3.2 * u;
      final y = 0.82 - 0.22 * math.sin(u * math.pi);
      blob(1.3, x, y, Glow.warm, 4, 0.012);
    }
    // Traffic crossing at two distances, and a cyclist closer in. From the
    // side a car shows a head light at the front and a tail light behind.
    void car(double d, double x0, double speed) {
      final dir = speed.sign;
      at(d).moverBuild
        ..addAll([x0 + dir * 2.1, -0.85, speed, Glow.cool.toDouble()])
        ..addAll([x0 - dir * 2.1, -0.72, speed, Glow.red.toDouble()]);
    }

    car(9, -30, 12);
    car(9, 5, 12);
    car(16, 20, -10);
    car(16, -12, -10);
    car(16, -35, -10);
    at(5.5).moverBuild
      ..addAll([-7.85, -0.55, 5, Glow.cool.toDouble()])
      ..addAll([-8.15, -0.5, 5, Glow.red.toDouble()]);
    at(5.5).span = 12;
    at(9).span = 45;
    at(16).span = 50;

    layers = byDepth.values.toList()
      ..sort((a, b) => b.depth.compareTo(a.depth));
    for (final l in layers) {
      l.freeze(rng);
    }
    var most = 0;
    for (final l in layers) {
      for (final s in l.still) {
        most = math.max(most, s.length);
      }
      most = math.max(most, l.movers.length);
    }
    largest = most;
  }

  /// Far to near.
  late final List<StreetLayer> layers;

  /// The longest list of numbers any one draw call needs.
  late final int largest;

  /// The distances in the street, for tap-to-focus.
  Iterable<double> get depths => layers.map((l) => l.depth);

  /// The distance of the light drawn nearest to [point] in [rect] (within
  /// [reach] pixels), for tap-to-focus; null if there is none.
  double? depthNear(Frame s, Rect rect, Offset point, {double reach = 44}) {
    final fp = StreetPainter.focalPixels(s.lens, rect.width);
    final cx = rect.center.dx - fp * math.tan(s.panX);
    final cy = rect.center.dy + fp * math.tan(s.panY);
    double? best;
    var bestDistance = reach * reach;
    for (final layer in layers) {
      final k = fp / layer.depth;
      void consider(double x, double y) {
        final dx = cx + x * k - point.dx, dy = cy - y * k - point.dy;
        final d = dx * dx + dy * dy;
        if (d < bestDistance) {
          bestDistance = d;
          best = layer.depth;
        }
      }

      for (final list in layer.still) {
        for (var i = 0; i < list.length; i += 2) {
          consider(list[i], list[i + 1]);
        }
      }
      final m = layer.movers;
      for (var i = 0; i < m.length; i += 4) {
        final span = layer.span;
        consider(
          (m[i] + m[i + 2] * s.time + span) % (2 * span) - span,
          m[i + 1],
        );
      }
    }
    return best;
  }

  void _sign(
    StreetLayer layer,
    math.Random rng,
    String text,
    int colour, {
    required double x,
    required double y,
    required double width,
  }) {
    var pen = 0.0;
    final tris = <double>[];
    for (var n = 0; n < text.length; n++) {
      final code = text.codeUnitAt(n);
      final mask = Lcd.maskOf(code);
      for (var bit = 0; bit < Lcd.shapeCount; bit++) {
        if (mask & (1 << bit) == 0) continue;
        final poly = Lcd.polygons[bit];
        for (var k = 2; k + 3 < poly.length; k += 2) {
          tris.addAll([
            poly[0] + pen,
            poly[1],
            poly[k] + pen,
            poly[k + 1],
            poly[k + 2] + pen,
            poly[k + 3],
          ]);
        }
      }
      pen += Lcd.advanceOf(code);
    }
    final scale = width / pen;
    for (var t = 0; t < tris.length; t += 6) {
      for (var i = 0; i < 6; i++) {
        var u = rng.nextDouble(), v = rng.nextDouble();
        if (u + v > 1) {
          u = 1 - u;
          v = 1 - v;
        }
        final w = 1 - u - v;
        final px = tris[t] * w + tris[t + 2] * u + tris[t + 4] * v;
        final py = tris[t + 1] * w + tris[t + 3] * u + tris[t + 5] * v;
        layer.build[colour]
          ..add(x + px * scale)
          ..add(y + (0.5 - py) * scale);
      }
    }
  }
}

/// Draws a [StreetScene] for some [ShotSettings] into a rectangle. One per
/// view; it owns its scratch buffers, so painting allocates nothing.
class StreetPainter {
  StreetPainter(this.scene)
    : _points = Float32List(scene.largest * 2 + _rung),
      _lines = Float32List(scene.largest * 4 + _rung) {
    _pointViews = [
      for (var len = _rung; len < _points.length + _rung; len += _rung)
        Float32List.sublistView(_points, 0, math.min(len, _points.length)),
    ];
    _lineViews = [
      for (var len = _rung; len < _lines.length + _rung; len += _rung)
        Float32List.sublistView(_lines, 0, math.min(len, _lines.length)),
    ];
    for (var c = 0; c < streetColors.length; c++) {
      _colours.add([
        for (var a = 0; a <= 64; a++)
          Color(streetColors[c]).withValues(alpha: a / 64),
      ]);
    }
  }

  final StreetScene scene;
  final Float32List _points, _lines;
  late final List<Float32List> _pointViews, _lineViews;
  static const int _rung = 512;
  final List<List<Color>> _colours = [];
  final Paint _light = Paint()
    ..strokeCap = StrokeCap.round
    ..blendMode = BlendMode.plus;
  final Paint _grain = Paint()..strokeCap = StrokeCap.round;
  final Paint _sky = Paint();
  final Paint _look = Paint();
  final Float32List _grainPoints = Float32List(2 * 2400);
  Rect _skyRect = Rect.zero;
  int _skyLift = -1;

  /// Exaggeration of the physical blur: on a phone screen, true-to-life
  /// discs are a little timid.
  static const double blurBoost = 2.2;

  /// Radius of a light in perfect focus, in pixels at 400 px wide.
  static const double sharp = 1.1;

  static final List<Color> _grainLevels = [
    for (var a = 0; a <= 32; a++)
      Color.fromARGB((a * 255 / 32).round(), 0xE8, 0xE4, 0xDA),
  ];

  static const List<double> _monochrome = [
    0.30, 0.59, 0.11, 0, 0, //
    0.30, 0.59, 0.11, 0, 0, //
    0.30, 0.59, 0.11, 0, 0, //
    0, 0, 0, 1, 0,
  ];
  static const List<double> _warm = [
    1.08, 0.04, 0, 0, 6, //
    0.02, 0.98, 0, 0, 2, //
    0, 0.02, 0.82, 0, -4, //
    0, 0, 0, 1, 0,
  ];
  static const ColorFilter _monoFilter = ColorFilter.matrix(_monochrome);
  static const ColorFilter _warmFilter = ColorFilter.matrix(_warm);

  /// Pixels per metre at one metre away (the focal length in pixels) for a
  /// frame [width] pixels wide. Photos are upright, so the frame's width is
  /// the short (24 mm) side of the sensor.
  static double focalPixels(int lens, double width) =>
      width * kLenses[lens].focal / 24;

  /// Radius in pixels of a light [depth] metres away in a frame [width]
  /// pixels wide.
  static double radiusAt(Frame s, double depth, double width) {
    final f = kLenses[s.lens].focal / 1000;
    final focus = math.max(s.focus, f * 1.5);
    final coc =
        f * f * (depth - focus).abs() / (s.fNumber * depth * (focus - f));
    final px = coc / 0.024 * width * blurBoost / 2;
    final unit = width / 400;
    return math.min(sharp * unit + px, 0.12 * width);
  }

  /// Where on screen a light at ([x], [y]) metres, [depth] metres away,
  /// lands in [rect]. Writes x, y into [out] at [i].
  static void project(
    Frame s,
    Rect rect,
    double x,
    double y,
    double depth,
    Float32List out,
    int i,
  ) {
    final fp = focalPixels(s.lens, rect.width);
    out[i] = rect.center.dx + fp * (x / depth - math.tan(s.panX));
    out[i + 1] = rect.center.dy - fp * (y / depth - math.tan(s.panY));
  }

  /// Draws the frame. [clip] keeps everything inside [rect].
  void paint(Canvas canvas, Rect rect, Frame s, {bool clip = true}) {
    final error = Exposure.error(s.fNumber, s.shutter, s.iso).clamp(-5.0, 5.0);
    final gain = math.pow(2, error).toDouble();
    if (clip) {
      canvas
        ..save()
        ..clipRect(rect);
    }
    final looked = s.look != 0;
    if (looked) {
      canvas.saveLayer(
        rect,
        _look..colorFilter = s.look == 1 ? _monoFilter : _warmFilter,
      );
    }
    // Night sky over the street: lifts toward grey when overexposed. The
    // gradient is only rebuilt when the frame or the lift changes.
    final lift = (32 * math.min(1.0, 0.18 * math.max(0.0, gain - 0.6))).round();
    if (lift != _skyLift || rect != _skyRect) {
      _skyLift = lift;
      _skyRect = rect;
      _sky.shader = Gradient.linear(rect.topCenter, rect.bottomCenter, [
        Color.lerp(
          const Color(0xFF0B1020),
          const Color(0xFF5A6478),
          lift / 32,
        )!,
        Color.lerp(
          const Color(0xFF07080B),
          const Color(0xFF3A3A40),
          lift / 32,
        )!,
      ]);
    }
    canvas.drawRect(rect, _sky);

    final fp = focalPixels(s.lens, rect.width);
    final cx = rect.center.dx - fp * math.tan(s.panX);
    final cy = rect.center.dy + fp * math.tan(s.panY);
    final unit = rect.width / 400;
    final layers = scene.layers;
    for (var li = 0; li < layers.length; li++) {
      final layer = layers[li];
      final d = layer.depth;
      final r = radiusAt(s, d, rect.width);
      // Light is shared out over the disc: four times the area, a quarter
      // as bright. When that gets too faint to see, fewer discs are drawn
      // instead, so the total light stays the same.
      var alpha = 0.9 * gain * math.pow(sharp * unit / r, 2);
      if (gain > 1) alpha = math.min(alpha, 1.0);
      var share = 1.0;
      const minAlpha = 0.09;
      if (alpha < minAlpha) {
        share = alpha / minAlpha;
        alpha = minAlpha;
      }
      final bloom = gain > 1 ? 1 + 0.18 * Exposure.log2(gain) : 1.0;
      final width = 2 * r * bloom;
      final level = (alpha.clamp(0.0, 1.0) * 64).round();
      if (level == 0) continue;
      final k = fp / d;
      final margin = r * bloom + 2;
      for (var c = 0; c < streetColors.length; c++) {
        final list = layer.still[c];
        final pairs = list.length ~/ 2;
        if (pairs == 0) continue;
        final take = math.max(1, (pairs * share).ceil());
        var o = 0;
        for (var i = 0; i < take; i++) {
          final px = cx + list[i * 2] * k;
          final py = cy - list[i * 2 + 1] * k;
          if (px < rect.left - margin ||
              px > rect.right + margin ||
              py < rect.top - margin ||
              py > rect.bottom + margin) {
            continue;
          }
          _points[o++] = px;
          _points[o++] = py;
        }
        if (o == 0) continue;
        final view = _pointViews[(o - 1) ~/ _rung];
        for (var n = o; n < view.length; n++) {
          _points[n] = -1e5;
        }
        canvas.drawRawPoints(
          PointMode.points,
          view,
          _light
            ..strokeWidth = width
            ..color = _colours[c][level],
        );
      }
      final movers = layer.movers;
      if (movers.isEmpty) continue;
      // Moving lights: a streak covering where they went while the
      // shutter was open, its light spread along it.
      for (var c = 0; c < streetColors.length; c++) {
        var o = 0;
        var length = 0.0;
        for (var m = 0; m < movers.length; m += 4) {
          if (movers[m + 3].toInt() != c) continue;
          final speed = movers[m + 2];
          final span = layer.span;
          // Where it is now, looping over its span.
          final x1 = (movers[m] + speed * s.time + span) % (2 * span) - span;
          final x0 = x1 - speed * s.shutter;
          final y = movers[m + 1];
          _lines[o++] = cx + x0 * k;
          _lines[o++] = cy - y * k;
          _lines[o++] = cx + x1 * k;
          _lines[o++] = cy - y * k;
          length = math.max(length, (x1 - x0).abs() * k);
        }
        if (o == 0) continue;
        // Head and tail lights are far brighter than the street, so even
        // spread along a long streak they still burn in.
        final streak = 120 * alpha * width / (width + length);
        final lineLevel = (math.max(streak, 0.05).clamp(0.0, 1.0) * 64).round();
        final view = _lineViews[(o - 1) ~/ _rung];
        for (var n = o; n < view.length; n++) {
          _lines[n] = -1e5;
        }
        canvas.drawRawPoints(
          PointMode.lines,
          view,
          _light
            ..strokeWidth = width
            ..color = _colours[c][lineLevel],
        );
      }
    }
    // Grain: the higher the ISO, the more of it.
    final stops = Exposure.log2(s.iso / 100);
    final count = (stops * stops * 20 * (rect.width * rect.height) / 160000)
        .clamp(0, _grainPoints.length ~/ 2)
        .toInt();
    if (count > 0) {
      // A small generator inline: the same seed gives the same grain.
      var state = (s.seed * 2654435761 + 1013904223) & 0x7FFFFFFF;
      for (var i = 0; i < count; i++) {
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
        _grainPoints[i * 2] = rect.left + state / 0x7FFFFFFF * rect.width;
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
        _grainPoints[i * 2 + 1] = rect.top + state / 0x7FFFFFFF * rect.height;
      }
      for (var i = count * 2; i < _grainPoints.length; i++) {
        _grainPoints[i] = -1e5;
      }
      canvas.drawRawPoints(
        PointMode.points,
        _grainPoints,
        _grain
          ..strokeWidth = 1.3 * unit
          ..color = _grainLevels[(4 + stops * 1.6).round().clamp(0, 32)],
      );
    }
    if (looked) canvas.restore();
    if (clip) canvas.restore();
  }
}
