// A night scene made of points of light, with a working aperture.
//
// About 6,000 points sit on five planes at different distances (far city,
// mid city, the number 35, a ring, a few lights close by). Three of those
// planes have a front and a back layer, giving eight depths. For each depth
// the blur radius follows the thin-lens rule
//     radius is proportional to |1/distance - 1/focus| / f-number
// and every layer is one drawRawPoints call whose stroke width is that
// radius, so round points become bokeh discs. A disc four times the area
// carries a quarter of the light per pixel; once that would be too faint to
// see, the layer keeps its discs visible and draws fewer of them instead,
// so the total light on screen stays the same.

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../engine/lcd.dart';

/// One depth of the scene.
class FocusLayer {
  FocusLayer({
    required this.plane,
    required this.distance,
    required this.points,
    required math.Random shuffle,
    this.amber = false,
    this.gain = 1,
  }) : screen = Float32List(points.length) {
    // Shuffle so that any run of points from the start is an even sample of
    // the whole layer, then prepare views of growing length over the screen
    // buffer: drawing "the first n points" then needs no new object.
    for (var i = count - 1; i > 0; i--) {
      final j = shuffle.nextInt(i + 1);
      final x = points[i * 2], y = points[i * 2 + 1];
      points[i * 2] = points[j * 2];
      points[i * 2 + 1] = points[j * 2 + 1];
      points[j * 2] = x;
      points[j * 2 + 1] = y;
    }
    for (var n = 1; n < count; n = math.max(n + 1, (n * 1.05).ceil())) {
      prefixes.add(Float32List.sublistView(screen, 0, n * 2));
    }
    prefixes.add(screen);
  }

  /// Which of the five planes this depth belongs to (0 = farthest).
  final int plane;

  /// Metres from the lens.
  final double distance;

  /// x, y pairs in scene units: 1 is half the shorter side of the view.
  final Float32List points;

  /// The same points in pixels, refilled every frame.
  final Float32List screen;

  /// Views of [screen] holding its first 1, 2, 3 ... points, up to all.
  final List<Float32List> prefixes = [];

  final bool amber;

  /// Brightness of this layer's lights relative to the others.
  final double gain;

  int get count => points.length ~/ 2;

  /// The shortest view that holds at least [n] points.
  Float32List prefix(int n) {
    var lo = 0, hi = prefixes.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (prefixes[mid].length < n * 2) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return prefixes[lo];
  }
}

/// What the user has set: aperture, focus and where they have dragged the
/// view. Painters listen to it through `repaint:`.
class FocusFieldState extends ChangeNotifier {
  /// The full stops, widest first.
  static const List<double> stops = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16];

  double _stop = 0, _focus = 0.62, _panX = 0, _panY = 0;

  /// Position of the aperture ring: 0 = f/1.4 ... 7 = f/16, fractions in
  /// between while it is being turned.
  double get stop => _stop;
  set stop(double v) {
    v = v < 0 ? 0 : (v > stops.length - 1 ? stops.length - 1.0 : v);
    if (v == _stop) return;
    _stop = v;
    notifyListeners();
  }

  /// Position of the focus ruler: 0 = closest, 1 = infinity.
  double get focus => _focus;
  set focus(double v) {
    v = v < 0 ? 0 : (v > 1 ? 1 : v);
    if (v == _focus) return;
    _focus = v;
    notifyListeners();
  }

  /// How far the view has been dragged, -1..1 each way.
  double get panX => _panX;
  double get panY => _panY;
  void setPan(double x, double y) {
    x = x < -1 ? -1 : (x > 1 ? 1 : x);
    y = y < -1 ? -1 : (y > 1 ? 1 : y);
    if (x == _panX && y == _panY) return;
    _panX = x;
    _panY = y;
    notifyListeners();
  }

  /// The f-number, each stop being a factor of the square root of two.
  double get fNumber => 1.4 * math.pow(2, _stop / 2);

  /// Closest focus distance in metres; the ruler runs from here to infinity.
  static const double nearest = 0.7;

  /// Focus as 1 / distance in metres. The ruler is linear in this, the way
  /// a real focus ring is, which is why infinity is a place and not a limit.
  double get focusDioptres => (1 - _focus) / nearest;

  /// Focus distance in metres, or infinity.
  double get focusDistance =>
      focusDioptres < 1e-6 ? double.infinity : 1 / focusDioptres;
}

class FocusScene {
  FocusScene({int seed = 35}) {
    final rng = math.Random(seed);
    layers = [
      // Plane 0: the far city, two depths.
      FocusLayer(
        plane: 0,
        distance: 60,
        points: _city(rng, 1500, 0.02, 0.5),
        shuffle: rng,
      ),
      FocusLayer(
        plane: 0,
        distance: 24,
        points: _city(rng, 1100, -0.06, 0.62),
        shuffle: rng,
      ),
      // Plane 1: nearer streets, two depths.
      FocusLayer(
        plane: 1,
        distance: 9,
        points: _streets(rng, 900, -0.3),
        shuffle: rng,
      ),
      FocusLayer(
        plane: 1,
        distance: 5.5,
        points: _streets(rng, 700, -0.52),
        shuffle: rng,
      ),
      // Plane 2: the focal length, in lights.
      FocusLayer(
        plane: 2,
        distance: 3,
        points: _lettering(rng, '35', 1000, 0.92),
        shuffle: rng,
        amber: true,
        gain: 1.25,
      ),
      // Plane 3: a ring of lights.
      FocusLayer(
        plane: 3,
        distance: 1.7,
        points: _ring(rng, 520, 0.74),
        shuffle: rng,
      ),
      // Plane 4: a few lights close to the lens, two depths.
      FocusLayer(
        plane: 4,
        distance: 1.15,
        points: _scatter(rng, 120),
        shuffle: rng,
        gain: 1.4,
      ),
      FocusLayer(
        plane: 4,
        distance: 0.85,
        points: _scatter(rng, 70),
        shuffle: rng,
        amber: true,
        gain: 1.4,
      ),
    ];
    for (final layer in layers) {
      pointCount += layer.count;
    }
  }

  /// Far to near, which is also the order they are drawn in.
  late final List<FocusLayer> layers;
  int pointCount = 0;

  static const int planeCount = 5;

  /// Pixels of blur radius per dioptre of defocus at f/1 on a view whose
  /// shorter side is 400 px. Chosen so the closest lights at f/1.4, focused
  /// at infinity, become discs about 30 px across.
  static const double blurStrength = 36;

  /// Radius of a point that is perfectly in focus, in pixels.
  static const double sharpRadius = 1.15;

  /// Blur radius in pixels of a light [distance] metres away.
  static double blurRadius({
    required double distance,
    required double focusDioptres,
    required double fNumber,
    double viewScale = 1,
  }) {
    final defocus = (1 / distance - focusDioptres).abs();
    final r = blurStrength * viewScale * defocus / fNumber;
    return r < sharpRadius ? sharpRadius : r;
  }

  /// Light per pixel of a disc of [radius] relative to full white: the same
  /// light spread over the disc's area (inverse square of the radius).
  static double energy(double radius, double gain) {
    final k = sharpRadius / radius;
    return gain * 0.85 * k * k;
  }

  /// Discs are never drawn fainter than this. Fainter than that, fewer are
  /// drawn instead.
  static const double minDiscOpacity = 0.15;

  /// Opacity to draw a layer's discs with, given their [energy].
  static double discOpacity(double energy) =>
      energy > 1 ? 1 : (energy < minDiscOpacity ? minDiscOpacity : energy);

  /// Fraction of a layer's points to draw, given their [energy]: all of
  /// them until they would be too faint, then proportionally fewer.
  static double discFraction(double energy) =>
      energy >= minDiscOpacity ? 1 : energy / minDiscOpacity;

  /// How far a layer shifts when the view is dragged all the way, in scene
  /// units: near things move more than far ones.
  static double parallax(double distance) => 0.34 / (0.6 + distance);

  // --- Shapes ------------------------------------------------------------

  /// Buildings on a horizon: columns of lit windows on a grid.
  static Float32List _city(math.Random rng, int n, double base, double rise) {
    final out = Float32List(n * 2);
    var i = 0;
    while (i < n) {
      final x0 = -1.5 + rng.nextDouble() * 3;
      final width = 0.05 + rng.nextDouble() * 0.16;
      final height = rise * (0.25 + rng.nextDouble() * rng.nextDouble());
      final columns = 2 + rng.nextInt(5), rows = (height / 0.028).ceil();
      for (var c = 0; c < columns && i < n; c++) {
        for (var r = 0; r < rows && i < n; r++) {
          if (rng.nextDouble() > 0.45) continue;
          out[i * 2] = x0 + width * c / columns;
          out[i * 2 + 1] = base + r * 0.028;
          i++;
        }
      }
    }
    return out;
  }

  /// Rows of street lights running away from the viewer.
  static Float32List _streets(math.Random rng, int n, double y0) {
    final out = Float32List(n * 2);
    for (var i = 0; i < n; i++) {
      final lane = rng.nextInt(7);
      final t = rng.nextDouble();
      final x = -1.5 + 3 * rng.nextDouble();
      out[i * 2] = x + 0.02 * math.sin(lane * 2.1 + x * 5);
      out[i * 2 + 1] =
          y0 + lane * 0.045 + 0.012 * (t - 0.5) + 0.03 * math.sin(x * 3 + lane);
    }
    return out;
  }

  /// Points inside the lit segments of LCD lettering, centred, [width] wide.
  static Float32List _lettering(
    math.Random rng,
    String text,
    int n,
    double width,
  ) {
    final tris = <double>[], cumulative = <double>[];
    var pen = 0.0, total = 0.0;
    for (var c = 0; c < text.length; c++) {
      final code = text.codeUnitAt(c);
      final mask = Lcd.maskOf(code);
      for (var bit = 0; bit < Lcd.shapeCount; bit++) {
        if (mask & (1 << bit) == 0) continue;
        final poly = Lcd.polygons[bit];
        for (var k = 2; k + 3 < poly.length; k += 2) {
          final ax = poly[0] + pen, ay = poly[1];
          final bx = poly[k] + pen, by = poly[k + 1];
          final cx = poly[k + 2] + pen, cy = poly[k + 3];
          tris.addAll([ax, ay, bx, by, cx, cy]);
          total += ((bx - ax) * (cy - ay) - (cx - ax) * (by - ay)).abs() / 2;
          cumulative.add(total);
        }
      }
      pen += Lcd.advanceOf(code);
    }
    final line = pen - (Lcd.advance - Lcd.cellWidth - Lcd.slant);
    final scale = width / line;
    final out = Float32List(n * 2);
    for (var i = 0; i < n; i++) {
      final pick = rng.nextDouble() * total;
      var t = 0;
      while (cumulative[t] < pick && t < cumulative.length - 1) {
        t++;
      }
      var u = rng.nextDouble(), v = rng.nextDouble();
      if (u + v > 1) {
        u = 1 - u;
        v = 1 - v;
      }
      final w = 1 - u - v, k = t * 6;
      out[i * 2] =
          (tris[k] * w + tris[k + 2] * u + tris[k + 4] * v - line / 2) * scale;
      out[i * 2 + 1] =
          (0.5 - (tris[k + 1] * w + tris[k + 3] * u + tris[k + 5] * v)) * scale;
    }
    return out;
  }

  static Float32List _ring(math.Random rng, int n, double radius) {
    final out = Float32List(n * 2);
    for (var i = 0; i < n; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final r = radius + (rng.nextDouble() - 0.5) * 0.035;
      out[i * 2] = r * math.cos(a);
      out[i * 2 + 1] = r * math.sin(a);
    }
    return out;
  }

  static Float32List _scatter(math.Random rng, int n) {
    final out = Float32List(n * 2);
    for (var i = 0; i < n; i++) {
      out[i * 2] = (rng.nextDouble() - 0.5) * 3.2;
      out[i * 2 + 1] = (rng.nextDouble() - 0.5) * 2.6;
    }
    return out;
  }
}

/// Draws a [FocusScene] for the current [FocusFieldState]. One draw call per
/// layer, into buffers allocated once.
class FocusFieldPainter {
  FocusFieldPainter(this.scene) {
    for (final layer in scene.layers) {
      _paints.add(Paint()..strokeCap = StrokeCap.round);
      _colors.add([
        for (var level = 0; level <= _levels; level++)
          Color.fromARGB(
            (255 * level / _levels).round(),
            layer.amber ? 0xFF : 0xF4,
            layer.amber ? 0xB6 : 0xEC,
            layer.amber ? 0x2A : 0xDC,
          ),
      ]);
    }
  }

  final FocusScene scene;
  final List<Paint> _paints = [];
  final List<List<Color>> _colors = [];
  static const int _levels = 255;

  /// Blur radius and number of discs each layer was drawn with last time
  /// (for tests and tuning).
  final Float32List lastRadius = Float32List(8);
  final Int32List lastCount = Int32List(8);

  void paint(Canvas canvas, Size size, FocusFieldState state) {
    final unit = math.min(size.width, size.height) / 2;
    final cx = size.width / 2, cy = size.height * 0.48;
    final dioptres = state.focusDioptres, f = state.fNumber;
    final viewScale = unit / 200;
    for (var l = 0; l < scene.layers.length; l++) {
      final layer = scene.layers[l];
      final radius = FocusScene.blurRadius(
        distance: layer.distance,
        focusDioptres: dioptres,
        fNumber: f,
        viewScale: viewScale,
      );
      final energy = FocusScene.energy(radius / viewScale, layer.gain);
      var count = (layer.count * FocusScene.discFraction(energy)).round();
      if (count < 1) count = 1;
      final view = layer.prefix(count);
      lastRadius[l] = radius;
      lastCount[l] = view.length ~/ 2;

      final shift = FocusScene.parallax(layer.distance);
      final ox = cx + state.panX * shift * unit;
      final oy = cy + state.panY * shift * unit;
      final src = layer.points;
      for (var i = 0; i < view.length; i += 2) {
        view[i] = ox + src[i] * unit;
        view[i + 1] = oy - src[i + 1] * unit;
      }
      canvas.drawRawPoints(
        PointMode.points,
        view,
        _paints[l]
          ..strokeWidth = radius * 2
          ..color =
              _colors[l][(FocusScene.discOpacity(energy) * _levels).round()],
      );
    }
  }
}
