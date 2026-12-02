import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app/scope.dart';
import '../app/tokens.dart';
import '../engine/engine.dart';
import '../engine/lcd.dart';

/// Frames per second and average frame cost, from the engine's own timings.
class FrameStats extends ChangeNotifier {
  static const int _window = 90;
  final List<int> _vsync = List.filled(_window, 0);
  final List<int> _cost = List.filled(_window, 0);
  int _count = 0;
  bool _listening = false;

  double fps = 0;

  /// Build + raster time of an average frame, in milliseconds.
  double frameMs = 0;

  void start() {
    if (_listening) return;
    _listening = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_listening) return;
    _listening = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      addFrame(
        t.timestampInMicroseconds(FramePhase.vsyncStart),
        t.buildDuration.inMicroseconds + t.rasterDuration.inMicroseconds,
      );
    }
    notifyListeners();
  }

  /// Records one frame: when it started and what it cost, in microseconds.
  @visibleForTesting
  void addFrame(int vsyncMicros, int costMicros) {
    _vsync[_count % _window] = vsyncMicros;
    _cost[_count % _window] = costMicros;
    _count++;
    final n = _count < _window ? _count : _window;
    var first = _vsync[0], last = _vsync[0], total = 0;
    for (var i = 0; i < n; i++) {
      if (_vsync[i] < first) first = _vsync[i];
      if (_vsync[i] > last) last = _vsync[i];
      total += _cost[i];
    }
    frameMs = total / n / 1000;
    fps = n > 1 && last > first ? (n - 1) * 1e6 / (last - first) : 0;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

/// A small overlay with live numbers: frames per second, frame cost,
/// triangles drawn and points in the cloud. Shown while
/// [KamraEngine.hudVisible] is true; costs nothing while hidden.
class HudOverlay extends StatelessWidget {
  const HudOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: engine.hudVisible,
      builder: (context, visible, _) =>
          visible ? _Hud(engine: engine) : const SizedBox.shrink(),
    );
  }
}

class _Hud extends StatefulWidget {
  const _Hud({required this.engine});
  final KamraEngine engine;

  @override
  State<_Hud> createState() => _HudState();
}

class _HudState extends State<_Hud> {
  final FrameStats _stats = FrameStats();

  @override
  void initState() {
    super.initState();
    _stats.start();
  }

  @override
  void dispose() {
    _stats.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Semantics(
        label: 'Performance overlay',
        child: Container(
          key: const ValueKey('hud'),
          decoration: BoxDecoration(
            color: KColors.ink.withValues(alpha: 0.86),
            border: Border.all(color: KColors.hairline),
          ),
          child: CustomPaint(
            size: const Size(132, 92),
            painter: _HudPainter(_stats, widget.engine),
          ),
        ),
      ),
    );
  }
}

class _HudPainter extends CustomPainter {
  _HudPainter(this.stats, this.engine) : super(repaint: stats) {
    const labels = ['FPS', 'MS', 'TRI', 'PTS'];
    for (var i = 0; i < labels.length; i++) {
      _labels.add(
        TextPainter(
          text: TextSpan(
            text: labels[i],
            style: KType.label.copyWith(fontSize: 9),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
      );
      _labelAt.add(Offset(10, 11.0 + i * 19));
    }
  }

  final FrameStats stats;
  final KamraEngine engine;
  final List<TextPainter> _labels = [];
  final List<Offset> _labelAt = [];
  final LcdFont _font = LcdFont.of(12);
  final LcdBuffer _text = LcdBuffer(6);
  final Paint _lit = Paint()..color = KColors.paper;
  final Paint _accent = Paint()..color = KColors.amber;
  final Paint _ghost = Paint()..color = KColors.paper.withValues(alpha: 0.08);

  void _row(Canvas canvas, int row, Paint paint) {
    _font.paint(
      canvas,
      122 - _font.measure(_text),
      10.0 + row * 19,
      _text,
      paint,
      ghost: _ghost,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _labels.length; i++) {
      _labels[i].paint(canvas, _labelAt[i]);
    }
    _text
      ..clear()
      ..addInt(stats.fps.round().clamp(0, 999), minDigits: 3);
    _row(canvas, 0, _accent);
    _text
      ..clear()
      ..addFixed(stats.frameMs.clamp(0, 99.9), decimals: 1, minIntDigits: 2);
    _row(canvas, 1, _lit);
    _text
      ..clear()
      ..addInt(engine.renderer.visibleTriangles, minDigits: 5);
    _row(canvas, 2, _lit);
    _text
      ..clear()
      ..addInt(engine.cloud.count, minDigits: 5);
    _row(canvas, 3, _lit);
  }

  @override
  bool shouldRepaint(_HudPainter old) =>
      old.stats != stats || old.engine != engine;
}
