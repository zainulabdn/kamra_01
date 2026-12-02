import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../debug/launch_flags.dart';
import '../home/home_layout.dart';
import 'boot_sequence.dart';

/// Plays [BootSequence] once, then calls [onDone]. Tap anywhere to skip.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  /// Key of the repaint boundary around the boot scene (used by tests).
  static const Key sceneKey = ValueKey('boot-scene');

  @override
  State<BootScreen> createState() => BootScreenState();
}

class _Repaint extends ChangeNotifier {
  void fire() => notifyListeners();
}

class BootScreenState extends State<BootScreen>
    with SingleTickerProviderStateMixin {
  BootSequence? _sequence;
  late final Ticker _ticker;
  final _Repaint _repaint = _Repaint();
  Duration _last = Duration.zero;
  bool _finished = false;

  @visibleForTesting
  BootSequence get sequence => _sequence!;

  @visibleForTesting
  int buildCount = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sequence != null) return;
    final sequence = _sequence = BootSequence(KamraScope.of(context))..reset();
    if (kBootFreeze.isNotEmpty) {
      final until = double.parse(kBootFreeze);
      while (sequence.time < until) {
        sequence.advance(1 / 60);
      }
    } else {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.04);
    _last = elapsed;
    final sequence = _sequence!..advance(dt);
    if (sequence.done) {
      _finish();
    } else {
      _repaint.fire();
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _ticker.stop();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    buildCount++;
    return Semantics(
      label: '${Brand.product}. Starting. Double tap to skip.',
      button: true,
      onTap: _finish,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: ColoredBox(
          color: KColors.ink,
          child: RepaintBoundary(
            key: BootScreen.sceneKey,
            child: CustomPaint(
              size: Size.infinite,
              painter: _BootPainter(
                _sequence!,
                _repaint,
                MediaQuery.paddingOf(context).top,
                MediaQuery.paddingOf(context).bottom +
                    HomeLayout.bottomReserve(
                      MediaQuery.sizeOf(context).width,
                      MediaQuery.textScalerOf(context),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BootPainter extends CustomPainter {
  _BootPainter(
    this.sequence,
    Listenable repaint,
    this.insetTop,
    this.bottomReserve,
  ) : super(repaint: repaint);

  final BootSequence sequence;
  final double insetTop, bottomReserve;
  final Paint _layer = Paint();
  static final List<Color> _alphas = [
    for (var i = 0; i <= 32; i++)
      Color.fromARGB((255 * i / 32).round(), 255, 255, 255),
  ];

  @override
  void paint(Canvas canvas, Size size) => sequence.paint(
    canvas,
    size,
    _layer,
    _alphas,
    insetTop: insetTop,
    bottomReserve: bottomReserve,
  );

  @override
  bool shouldRepaint(_BootPainter old) =>
      old.sequence != sequence ||
      old.insetTop != insetTop ||
      old.bottomReserve != bottomReserve;
}
