import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/lcd_text.dart';
import '../../app/tokens.dart';
import '../../debug/launch_flags.dart';
import '../../engine/lcd.dart';
import '../../motion/haptics.dart';
import '../../motion/reveal.dart';
import 'aperture_dial.dart';
import 'focus_scene.dart';

/// The focus playground: a night scene made of about 6,000 points of light.
/// Turn the aperture ring and move the focus ruler, and the points blur into
/// bokeh the way they would through a real lens.
class FocusFieldSection extends StatefulWidget {
  const FocusFieldSection({super.key, this.bottomInset = 0});

  /// Space at the bottom taken by something pinned over the page.
  final double bottomInset;

  static const Key sceneKey = ValueKey('focus-scene');
  static const Key dialKey = ValueKey('aperture-dial');
  static const Key rulerKey = ValueKey('focus-ruler');

  @override
  State<FocusFieldSection> createState() => FocusFieldSectionState();
}

class FocusFieldSectionState extends State<FocusFieldSection>
    with SingleTickerProviderStateMixin {
  final FocusFieldState _state = FocusFieldState();
  late final FocusScene _scene = FocusScene();
  late final FocusFieldPainter _painter = FocusFieldPainter(_scene);
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<double> _stopValue = ValueNotifier(0);
  final ValueNotifier<double> _focusValue = ValueNotifier(0);
  // What a screen reader announces; only changes when a control settles.
  final ValueNotifier<int> _spokenStop = ValueNotifier(0);
  final ValueNotifier<int> _spokenFocus = ValueNotifier(0);
  Duration _last = Duration.zero;
  bool _turning = false, _panning = false;
  int _detent = 0;
  double _width = 400, _rulerHeight = 300;

  @visibleForTesting
  FocusFieldState get state => _state;

  @visibleForTesting
  FocusFieldPainter get painter => _painter;

  @override
  void initState() {
    super.initState();
    _state.addListener(_mirror);
    if (kFocusPreset.isNotEmpty) {
      final v = kFocusPreset.split(',').map(double.parse).toList();
      _state
        ..stop = v[0]
        ..focus = v[1];
      _detent = _state.stop.round();
      _spokenStop.value = _detent;
    }
    _mirror();
    _spokenFocus.value = (_state.focus * 10).round();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _state.dispose();
    _stopValue.dispose();
    _focusValue.dispose();
    _spokenStop.dispose();
    _spokenFocus.dispose();
    super.dispose();
  }

  // The LCD readouts follow plain numbers.
  void _mirror() {
    _stopValue.value = _state.stop.roundToDouble();
    _focusValue.value = _state.focus;
  }

  void _setStop(double stop) {
    _state.stop = stop;
    final detent = _state.stop.round();
    if (detent != _detent) {
      _detent = detent;
      Haptics.tick();
    }
  }

  /// Turns the ring to a full stop (accessibility actions and snapping).
  void _stepStop(int by) {
    _setStop((_state.stop.round() + by).toDouble());
    _spokenStop.value = _state.stop.round();
  }

  void _stepFocus(int by) {
    _state.focus = _state.focus + by * 0.1;
    _spokenFocus.value = (_state.focus * 10).round();
  }

  void _settle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _setStop(_state.stop.roundToDouble());
      _spokenStop.value = _state.stop.round();
      return;
    }
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  // After the finger lifts, the ring eases into the nearest stop.
  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    final target = _state.stop.roundToDouble();
    final next =
        _state.stop + (target - _state.stop) * (1 - math.exp(-dt * 20));
    if (_turning || (target - next).abs() < 0.002) {
      if (!_turning) _setStop(target);
      _ticker.stop();
      _spokenStop.value = _state.stop.round();
      return;
    }
    _setStop(next);
  }

  static void _formatAperture(LcdBuffer b, double stop) {
    b.addText('f/');
    writeFNumber(b, stop.round());
  }

  static void _formatFocus(LcdBuffer b, double focus) {
    final dioptres = (1 - focus) / FocusFieldState.nearest;
    if (dioptres < 0.02) {
      b.addText('INF');
    } else {
      final metres = 1 / dioptres;
      b
        ..addFixed(metres, decimals: metres < 10 ? 2 : 1)
        ..addText('M');
    }
  }

  static String _spokenDistance(int tenths) {
    final dioptres = (1 - tenths / 10) / FocusFieldState.nearest;
    return dioptres < 0.02
        ? 'infinity'
        : '${(1 / dioptres).toStringAsFixed(1)} metres';
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: KColors.ink,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                // Clear of the status bar and the page's fixed top bar.
                padding: EdgeInsets.fromLTRB(
                  KSpace.l,
                  MediaQuery.paddingOf(context).top + 64,
                  KSpace.l,
                  0,
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecodeText('03 / FOCUS', style: KType.label),
                    SizedBox(height: KSpace.s),
                    RevealText(
                      'Play with the light.',
                      style: TextStyle(
                        fontFamily: KFonts.serif,
                        fontSize: 34,
                        height: 1.05,
                        color: KColors.paper,
                      ),
                      delay: Duration(milliseconds: 80),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KSpace.m),
              // The scene, with the focus ruler down its right-hand side.
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Semantics(
                      label:
                          'A night scene of ${_scene.pointCount} points of '
                          'light. Drag sideways to look around.',
                      child: Listener(
                        onPointerMove: (e) {
                          if (!_panning) return;
                          _state.setPan(
                            _state.panX,
                            _state.panY + e.delta.dy / (_width * 0.4),
                          );
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: (_) => _panning = true,
                          onHorizontalDragUpdate: (d) => _state.setPan(
                            _state.panX + d.primaryDelta! / (_width * 0.4),
                            _state.panY,
                          ),
                          onHorizontalDragEnd: (_) => _panning = false,
                          onHorizontalDragCancel: () => _panning = false,
                          child: ClipRect(
                            child: RepaintBoundary(
                              key: FocusFieldSection.sceneKey,
                              child: CustomPaint(
                                painter: _ScenePainter(_painter, _state),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: KSpace.m,
                      bottom: KSpace.m,
                      width: 64,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          _rulerHeight = box.maxHeight - 2 * _RulerPainter.pad;
                          return ValueListenableBuilder<int>(
                            valueListenable: _spokenFocus,
                            builder: (context, tenths, child) => Semantics(
                              label: 'Focus distance',
                              slider: true,
                              value: _spokenDistance(tenths),
                              increasedValue: _spokenDistance(
                                math.min(10, tenths + 1),
                              ),
                              decreasedValue: _spokenDistance(
                                math.max(0, tenths - 1),
                              ),
                              onIncrease: () => _stepFocus(1),
                              onDecrease: () => _stepFocus(-1),
                              child: child,
                            ),
                            child: GestureDetector(
                              key: FocusFieldSection.rulerKey,
                              behavior: HitTestBehavior.opaque,
                              // Up is further away, like lifting your gaze.
                              onVerticalDragUpdate: (d) => _state.focus =
                                  _state.focus - d.primaryDelta! / _rulerHeight,
                              onVerticalDragEnd: (_) => _spokenFocus.value =
                                  (_state.focus * 10).round(),
                              child: CustomPaint(
                                painter: _RulerPainter(_state),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              // Readouts.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KSpace.l,
                  KSpace.m,
                  KSpace.l,
                  0,
                ),
                child: IgnorePointer(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      LcdValue(
                        key: const ValueKey('aperture-readout'),
                        value: _stopValue,
                        format: _formatAperture,
                        cells: 5,
                        height: 24,
                        color: KColors.amber,
                      ),
                      const Spacer(),
                      const Text('FOCUS  ', style: KType.label),
                      LcdValue(
                        key: const ValueKey('focus-readout'),
                        value: _focusValue,
                        format: _formatFocus,
                        cells: 5,
                        height: 16,
                      ),
                    ],
                  ),
                ),
              ),
              // The aperture ring.
              SizedBox(
                height: 150,
                child: ValueListenableBuilder<int>(
                  valueListenable: _spokenStop,
                  builder: (context, stop, child) => Semantics(
                    label: 'Aperture',
                    slider: true,
                    value: 'f ${FocusFieldState.stops[stop]}',
                    increasedValue:
                        'f ${FocusFieldState.stops[math.min(7, stop + 1)]}',
                    decreasedValue:
                        'f ${FocusFieldState.stops[math.max(0, stop - 1)]}',
                    onIncrease: () => _stepStop(1),
                    onDecrease: () => _stepStop(-1),
                    child: child,
                  ),
                  child: GestureDetector(
                    key: FocusFieldSection.dialKey,
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _turning = true,
                    // Dragging left brings the next, smaller aperture round.
                    onHorizontalDragUpdate: (d) => _setStop(
                      _state.stop -
                          d.primaryDelta! /
                              ApertureDialPainter.pixelsPerStop(_width),
                    ),
                    onHorizontalDragEnd: (_) {
                      _turning = false;
                      _settle();
                    },
                    onHorizontalDragCancel: () {
                      _turning = false;
                      _settle();
                    },
                    child: CustomPaint(painter: ApertureDialPainter(_state)),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  bottom:
                      MediaQuery.paddingOf(context).bottom +
                      widget.bottomInset +
                      KSpace.m,
                ),
                child: const Center(
                  child: Text(
                    'TURN THE RING  ·  SLIDE THE RULER',
                    style: KType.label,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.painter, this.state) : super(repaint: state);

  final FocusFieldPainter painter;
  final FocusFieldState state;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, size, state);

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.painter != painter || oldDelegate.state != state;
}

/// The focus ruler: a vertical scale from the closest distance at the bottom
/// to infinity at the top, with an amber marker at the current focus.
class _RulerPainter extends CustomPainter {
  _RulerPainter(this.state) : super(repaint: state);

  final FocusFieldState state;

  /// Space above and below the scale.
  static const double pad = 12;

  // Distances marked on the scale, in metres (0 = infinity).
  static const List<double> _marks = [0, 10, 3, 1.5, 1, 0.7];
  static const List<String> _labels = ['INF', '10', '3', '1.5', '1', '0.7'];

  final LcdFont _font = LcdFont.of(9);
  late final List<LcdBuffer> _text = [
    for (final label in _labels) LcdBuffer.text(label),
  ];
  final Paint _track = Paint()..color = KColors.hairline;
  final Paint _mark = Paint()..color = KColors.paperDim;
  final Paint _lit = Paint()..color = KColors.paperDim;
  final Paint _amber = Paint()..color = KColors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - KSpace.l;
    final height = size.height - 2 * pad;
    canvas.drawRect(Rect.fromLTWH(x, pad, 1, height), _track);
    for (var i = 0; i < _marks.length; i++) {
      final dioptres = _marks[i] == 0 ? 0.0 : 1 / _marks[i];
      final u = 1 - dioptres * FocusFieldState.nearest;
      final y = pad + height * (1 - u);
      canvas.drawRect(Rect.fromLTWH(x - 6, y - 0.5, 7, 1), _mark);
      _font.paint(
        canvas,
        x - 12 - _font.measure(_text[i]),
        y - 4.5,
        _text[i],
        _lit,
      );
    }
    final y = pad + height * (1 - state.focus);
    canvas.drawRect(Rect.fromLTWH(x - 16, y - 1.5, 22, 3), _amber);
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) => oldDelegate.state != state;
}
