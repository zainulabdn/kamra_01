import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../engine/math3d.dart';

/// One pass of the pipeline, as the how-it's-made screen tells it.
class HowStage {
  const HowStage(this.title, this.body, this.unit, this.figure);

  final String title, body;

  /// The label next to the stage's live figure, e.g. "VERTICES".
  final String unit;

  /// Writes the figure (from the engine as it is right now) into an LCD
  /// buffer. Called while painting: must not allocate.
  final void Function(KamraEngine engine, LcdBuffer out) figure;
}

final List<HowStage> howStages = [
  HowStage(
    'Vertices',
    'Every corner of every part. Each frame, each one is turned and '
        'projected onto the glass of your screen, in Dart.',
    'VERTICES',
    (e, b) => b.addInt(e.model.vertexCount, minDigits: 5),
  ),
  HowStage(
    'Triangles',
    'Joined three at a time. This is every triangle in the camera, the '
        'front ones and the back ones.',
    'TRIANGLES',
    (e, b) => b.addInt(e.model.triangleCount, minDigits: 5),
  ),
  HowStage(
    'Hidden faces',
    'Triangles that face away from you are dropped before anything is '
        'drawn. Turn it, and the count changes.',
    'DRAWN',
    (e, b) => b.addInt(e.renderer.visibleTriangles, minDigits: 5),
  ),
  HowStage(
    'Draw order',
    'There is no depth buffer. Parts are drawn back to front, and planes '
        'between them decide the order: first in blue, last in amber.',
    'PARTS',
    (e, b) => b.addInt(e.model.parts.length, minDigits: 2),
  ),
  HowStage(
    'Light',
    'A key light, a fill, a highlight and a rim, worked out for every '
        'corner. Then all of it goes to the GPU in a single call.',
    'DRAW CALL',
    (e, b) => b.addInt(1, minDigits: 2),
  ),
];

/// How strongly stage [index] shows at scrub [progress] (0..1): fully
/// inside its share of the scrub, cross-fading with its neighbours near the
/// edges. The first and last stay on at the very ends.
double howStageWeight(int index, double progress) {
  final n = howStages.length;
  const fade = 0.12; // in stages
  final s = progress * n;
  double smooth(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t * (3 - 2 * t));
  final rise = index == 0 ? 1.0 : smooth((s - index + fade) / (2 * fade));
  final fall = index == n - 1
      ? 1.0
      : smooth((index + 1 + fade - s) / (2 * fade));
  return rise < fall ? rise : fall;
}

/// Draws the camera at whatever pass of the pipeline the scrub has reached,
/// turning once over the whole scrub. A pure function of progress.
class HowScenePainter extends CustomPainter {
  HowScenePainter({required this.engine, required this.progress, this.top})
    : super(repaint: Listenable.merge([progress, top]));

  final KamraEngine engine;
  final ValueListenable<double> progress;

  /// Where the top of the pinned section is on screen (0 while pinned).
  final ValueListenable<double>? top;

  final Paint _dot = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.8;
  // Lines this thin on a dense screen do not need anti-aliasing, and it
  // halves the cost of drawing fifteen thousand of them.
  final Paint _line = Paint()
    ..strokeWidth = 0.6
    ..isAntiAlias = false;
  final Paint _amber = Paint()
    ..strokeWidth = 0.8
    ..isAntiAlias = false;
  final Paint _layer = Paint();
  static final List<Color> _paper = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 0xEF, 0xEA, 0xE0),
  ];
  static final List<Color> _amberLevels = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 0xFF, 0xB0, 0x00),
  ];
  static final List<Color> _alphas = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 255, 255, 255),
  ];

  static int _level(double a) => (a.clamp(0.0, 1.0) * 32).round();

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value.clamp(0.0, 1.0);
    final y0 = top?.value ?? 0;
    if (y0 >= size.height || y0 <= -size.height) return;
    final w0 = howStageWeight(0, p), w1 = howStageWeight(1, p);
    final w2 = howStageWeight(2, p), w3 = howStageWeight(3, p);
    final w4 = howStageWeight(4, p);
    final renderer = engine.renderer;
    final solid = w3 + w4;
    renderer
      ..lighting = solid > 0 ? w4 / solid : 1
      ..orderTint = solid > 0 ? w3 / solid : 0
      ..update(
        yaw: (28 + 360 * p) * degrees,
        pitch: 12 * degrees,
        cx: size.width / 2,
        cy: y0 + size.height * 0.42,
        scale: size.width * 0.8 / Kamra01.width,
        pivotZ: Kamra01.pivotRest,
      );
    final wire = engine.variant.wire;
    if (w0 > 0) {
      wire.drawVertices(
        canvas,
        renderer,
        _dot..color = _paper[_level(0.85 * w0)],
      );
    }
    // Every edge is drawn once: the edges of faces that look at you belong
    // to both line passes, the rest only to the first.
    final front = 0.32 * w1 + 0.62 * w2;
    if (front > 0) {
      wire
        ..update(renderer)
        ..draw(
          canvas,
          _line..color = _paper[_level(front)],
          _amber..color = _amberLevels[_level(0.5 * w1 + 0.9 * w2)],
          _line,
        );
    }
    if (w1 > 0) {
      wire
        ..update(renderer, backOnly: true)
        ..draw(
          canvas,
          _line..color = _paper[_level(0.32 * w1)],
          _amber..color = _amberLevels[_level(0.5 * w1)],
          _line,
        );
    }
    if (solid > 0) {
      final layered = solid < 1;
      if (layered) {
        canvas.saveLayer(null, _layer..color = _alphas[_level(solid)]);
      }
      renderer.draw(canvas);
      if (layered) canvas.restore();
    }
    // The renderer is shared: leave it as everyone else expects it.
    renderer
      ..lighting = 1
      ..orderTint = 0;
  }

  @override
  bool shouldRepaint(HowScenePainter oldDelegate) =>
      oldDelegate.engine != engine ||
      oldDelegate.progress != progress ||
      oldDelegate.top != top;
}
