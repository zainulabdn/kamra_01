// Proves the draw order instead of eyeballing it.
//
// The renderer has no depth buffer; it relies on drawing things in the right
// order. This test re-rasterises exactly what the renderer submits, twice:
// once in submission order (what the screen shows) and once with a real
// depth buffer (the truth). Any pixel where the two disagree about which
// part is in front is a draw-order mistake.

import 'dart:typed_data';

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/mesh.dart';
import 'package:kamra_01/engine/renderer.dart';
import 'package:kamra_01/features/home/home_scene.dart';
import 'package:kamra_01/features/product/exploded_view.dart';

const int _size = 150;

/// Depth differences below this (in millimetres) are treated as a tie:
/// surfaces that touch or sit a hair apart cannot be told apart on screen.
const double _tieMm = 0.7;

class _Checker {
  _Checker(
    this.model, {
    SceneRenderer? renderer,
    this.width = _size,
    this.height = _size,
  }) : renderer = renderer ?? SceneRenderer(model),
       _n = width * height,
       _nearest = Float32List(width * height),
       _nearestPart = Int16List(width * height),
       _shown = Float32List(width * height),
       _shownPart = Int16List(width * height),
       _glassThatShouldShow = Int16List(width * height),
       _glassShowing = Int16List(width * height),
       _ghost = Int16List(width * height),
       _lastGlass = Float32List(width * height),
       _glassOutOfOrder = Uint8List(width * height) {
    partOf = Int16List(model.vertexCount);
    for (var i = 0; i < model.parts.length; i++) {
      final p = model.parts[i];
      partOf.fillRange(p.vStart, p.vStart + p.vCount, i);
    }
  }

  final Model model;
  final SceneRenderer renderer;
  final int width, height;
  late final Int16List partOf;

  final int _n;

  // The truth: nearest solid surface per pixel (distance from the eye plane).
  final Float32List _nearest;
  final Int16List _nearestPart;
  // What the screen shows: the solid surface drawn last...
  final Float32List _shown;
  final Int16List _shownPart;
  // ...and the glass drawn on top of it.
  final Int16List _glassThatShouldShow;
  final Int16List _glassShowing;
  final Int16List _ghost;
  final Float32List _lastGlass;
  final Uint8List _glassOutOfOrder;

  /// Calls [fragment] for every pixel of every submitted triangle, in draw
  /// order, with the pixel's distance from the eye plane in millimetres.
  void _rasterise(
    double distance,
    void Function(int pixel, int part, bool glass, double dist) fragment,
  ) {
    final xy = renderer.screenPositions, depth = renderer.viewDepths;
    final idx = renderer.submittedIndices;
    for (var t = 0; t < renderer.submittedIndexCount; t += 3) {
      final a = idx[t], b = idx[t + 1], c = idx[t + 2];
      final part = partOf[a];
      final glass = model.parts[part].surface == Surface.glass;
      final ax = xy[a * 2], ay = xy[a * 2 + 1];
      final bx = xy[b * 2], by = xy[b * 2 + 1];
      final cx = xy[c * 2], cy = xy[c * 2 + 1];
      final area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
      if (area == 0) continue;
      // 1 / (distance - z) is what varies linearly across the screen.
      final qa = 1 / (distance - depth[a]);
      final qb = 1 / (distance - depth[b]);
      final qc = 1 / (distance - depth[c]);
      var x0 = [ax, bx, cx].reduce((p, q) => p < q ? p : q).floor();
      var x1 = [ax, bx, cx].reduce((p, q) => p > q ? p : q).ceil();
      var y0 = [ay, by, cy].reduce((p, q) => p < q ? p : q).floor();
      var y1 = [ay, by, cy].reduce((p, q) => p > q ? p : q).ceil();
      if (x0 < 0) x0 = 0;
      if (y0 < 0) y0 = 0;
      if (x1 > width - 1) x1 = width - 1;
      if (y1 > height - 1) y1 = height - 1;
      for (var y = y0; y <= y1; y++) {
        for (var x = x0; x <= x1; x++) {
          final px = x + 0.5, py = y + 0.5;
          final w0 = ((bx - px) * (cy - py) - (cx - px) * (by - py)) / area;
          final w1 = ((cx - px) * (ay - py) - (ax - px) * (cy - py)) / area;
          final w2 = 1 - w0 - w1;
          if (w0 < 0 || w1 < 0 || w2 < 0) continue;
          fragment(
            y * width + x,
            part,
            glass,
            1 / (w0 * qa + w1 * qb + w2 * qc),
          );
        }
      }
    }
  }

  /// Renders one pose and returns the wrong pixels, grouped by what went
  /// wrong ("A over B" = A is shown where B is really in front).
  Map<String, int> wrongPixels(double yaw, double pitch, double explode) {
    final distance = lerpDouble(460, 760, explode);
    renderer.update(
      yaw: yaw * degrees,
      pitch: pitch * degrees,
      explode: explode,
      cx: _size / 2,
      cy: _size / 2,
      scale: _size * 0.8 / Kamra01.width * lerpDouble(1, 0.5, explode),
      pivotZ: lerpDouble(Kamra01.pivotRest, Kamra01.pivotExploded, explode),
      distance: distance,
    );
    return wrongPixelsInFrame();
  }

  /// Checks whatever the renderer was last asked to draw.
  Map<String, int> wrongPixelsInFrame() {
    final distance = renderer.projector.distance;
    const far = 1e9;
    _nearest.fillRange(0, _n, far);
    _nearestPart.fillRange(0, _n, -1);
    _shown.fillRange(0, _n, far);
    _shownPart.fillRange(0, _n, -1);
    _glassThatShouldShow.fillRange(0, _n, 0);
    _glassShowing.fillRange(0, _n, 0);
    _ghost.fillRange(0, _n, -1);
    _lastGlass.fillRange(0, _n, far);
    _glassOutOfOrder.fillRange(0, _n, 0);

    // Pass 1: a depth buffer over the solid surfaces.
    _rasterise(distance, (i, part, glass, dist) {
      if (!glass && dist < _nearest[i]) {
        _nearest[i] = dist;
        _nearestPart[i] = part;
      }
    });
    // Pass 2: replay the draw order.
    _rasterise(distance, (i, part, glass, dist) {
      if (!glass) {
        _shown[i] = dist;
        _shownPart[i] = part;
        _glassShowing[i] = 0;
        _ghost[i] = -1;
        _lastGlass[i] = far;
        _glassOutOfOrder[i] = 0;
      } else if (dist < _nearest[i] - _tieMm) {
        // Glass in front of every solid surface: must end up visible, and
        // glass must be laid down far to near.
        _glassThatShouldShow[i]++;
        _glassShowing[i]++;
        if (dist > _lastGlass[i] + _tieMm) _glassOutOfOrder[i] = 1;
        _lastGlass[i] = dist;
      } else if (dist > _nearest[i] + _tieMm) {
        // Glass behind a solid surface: must end up covered.
        _ghost[i] = part;
      }
    });

    final wrong = <String, int>{};
    void report(String what) => wrong[what] = (wrong[what] ?? 0) + 1;
    String name(int part) => part < 0 ? 'nothing' : model.parts[part].name;
    for (var i = 0; i < _n; i++) {
      final shown = _shownPart[i], truth = _nearestPart[i];
      if (shown != truth && _shown[i] - _nearest[i] > _tieMm) {
        report('${name(shown)} over ${name(truth)}');
      }
      if (_ghost[i] >= 0) {
        report('${name(_ghost[i])} shows through ${name(truth)}');
      }
      if (_glassShowing[i] != _glassThatShouldShow[i]) {
        report('${name(shown)} hides glass');
      }
      if (_glassOutOfOrder[i] != 0) report('glass layers out of order');
    }
    return wrong;
  }
}

final _Checker _checkerFor35 = _Checker(buildKamra01());

void main() {
  final checker = _checkerFor35;

  /// Runs a sweep and fails with a readable list of what overlapped what.
  void sweep(
    Iterable<double> yaws,
    Iterable<double> pitches,
    Iterable<double> explodes, {
    int allowedPerPose = 0,
    _Checker? using,
  }) {
    final checker = using ?? _checkerFor35;
    final failures = <String>[];
    var poses = 0;
    for (final explode in explodes) {
      for (final pitch in pitches) {
        for (final yaw in yaws) {
          poses++;
          final wrong = checker.wrongPixels(yaw, pitch, explode);
          final total = wrong.values.fold(0, (a, b) => a + b);
          if (total > allowedPerPose) {
            final worst = wrong.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            failures.add(
              'yaw $yaw pitch $pitch explode $explode: $total px  '
              '${worst.take(3).map((e) => '${e.key} (${e.value})').join(', ')}',
            );
          }
        }
      }
    }
    expect(
      failures,
      isEmpty,
      reason:
          '${failures.length} of $poses poses have draw-order errors:\n'
          '${failures.take(40).join('\n')}',
    );
  }

  Iterable<double> range(double from, double to, double step) sync* {
    for (var v = from; v <= to + 1e-9; v += step) {
      yield v;
    }
  }

  test('assembled: a full turn at every pitch is exact', () {
    sweep(range(0, 357, 3), range(-25, 25, 5), [0]);
  });

  test('assembled: exact beyond the pitch limit too', () {
    sweep(range(0, 350, 10), [-40, -32, 32, 40], [0]);
  });

  // While the lens explodes, glass slides out of the rings. From the front
  // or the back (the product page shows it at three-quarters) every stage is
  // exact.
  test('exploding: exact within 60 degrees of the lens axis', () {
    sweep(
      const <double>[-60, -45, -30, -15, 0, 15, 30, 45, 60] +
          const <double>[120, 135, 150, 180, 210, 225, 240],
      [-20, 0, 14, 25],
      range(0.0125, 1, 0.0125),
    );
  });

  // Known limit: seen nearly side-on, a piece of glass that is half way out
  // of a ring cannot be put in an order that is right for both halves. The
  // renderer picks the order that hides a sliver of glass tint rather than
  // letting glass show through a ring. It lasts for a few percent of the
  // travel and stays under 0.15% of the frame.
  test('exploding: side-on views stay within a small error budget', () {
    sweep(
      const <double>[65, 70, 80, 90, 100, 110, 115] +
          const <double>[245, 250, 260, 270, 280, 290, 295],
      [-20, 0, 14, 25],
      range(0.025, 1, 0.025),
      allowedPerPose: 30,
    );
  });

  // A lens swap slides the lens straight out along its axis while turning
  // it. The lens is round, so the turn cannot change what hides what; the
  // slide can, and is checked here at every stage of its travel.
  test('a lens sliding off for a swap stays exact', () {
    final r = checker.renderer
      ..axisX = Kamra01.lensX
      ..axisY = Kamra01.lensY;
    try {
      for (final shift in [3.0, 12.0, 30.0, 70.0]) {
        r
          ..lensShift = shift
          ..lensTwist = shift * 0.07;
        sweep(range(0, 350, 10), [-20, 0, 14, 25], [0]);
      }
    } finally {
      r
        ..lensShift = 0
        ..lensTwist = 0;
    }
  });

  // The other two lenses share the keyer, so the same sweeps must hold.
  for (final lens in [kLenses.first, kLenses.last]) {
    test('the ${lens.label}: assembled and opened up, within 60 degrees of '
        'the lens axis, is exact', () {
      final c = _Checker(buildKamra01(lens: lens));
      sweep(range(0, 357, 6), range(-25, 25, 10), [0], using: c);
      sweep(
        const <double>[-60, -30, 0, 30, 60, 120, 150, 180, 210, 240],
        [-20, 0, 14, 25],
        range(0.05, 1, 0.05),
        using: c,
      );
    });
  }

  // The two places the app actually shows the lens opened up. These go
  // through the same code the screens use, at phone proportions.
  test('the scrubbed exploded view is exact at every scroll position', () {
    final engine = KamraEngine(wordmark: 'K', points: 10);
    final view = ExplodedView(engine);
    final checker = _Checker(
      engine.model,
      renderer: engine.renderer,
      width: 201,
      height: 437,
    );
    final failures = <String>[];
    for (var step = 0; step <= 400; step++) {
      final progress = step / 400;
      view.update(const Size(201, 437), progress, 0);
      final wrong = checker.wrongPixelsInFrame();
      if (wrong.isNotEmpty) failures.add('progress $progress: $wrong');
    }
    expect(failures, isEmpty, reason: failures.take(20).join('\n'));
  });

  test('the Home lens card is exact through its whole sway', () {
    final engine = KamraEngine(wordmark: 'K', points: 10);
    final page = ValueNotifier(1.0), time = ValueNotifier(0.0);
    final painter = HomeScenePainter(engine: engine, page: page, time: time);
    final checker = _Checker(
      engine.model,
      renderer: engine.renderer,
      width: 201,
      height: 437,
    );
    final failures = <String>[];
    for (var t = 0.0; t < 30; t += 0.11) {
      time.value = t;
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), const Size(201, 437));
      recorder.endRecording().dispose();
      final wrong = checker.wrongPixelsInFrame();
      if (wrong.isNotEmpty) failures.add('time $t: $wrong');
    }
    expect(failures, isEmpty, reason: failures.take(20).join('\n'));
  });
}
