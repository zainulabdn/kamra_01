import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../engine/engine.dart';
import '../../motion/haptics.dart';
import '../boot/boot_sequence.dart';

/// Changes the lens on the camera the way you would by hand.
///
/// The camera turns to face you and the lens unscrews and comes forward;
/// the camera makes one full turn, and while its back is to you (the lens
/// is hidden behind the body) the lens is exchanged; it comes round again
/// and the new lens screws home. With reduced motion the lens simply
/// changes.
class LensSwap {
  LensSwap(this.engine, TickerProvider vsync)
    : controller = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 1700),
      ) {
    controller
      ..addListener(_tick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
  }

  final KamraEngine engine;
  final AnimationController controller;

  /// How far the lens comes out (mm) and turns (radians) to unscrew.
  static const double travel = 16, unscrew = -1.6;

  int _to = 0;
  double _yaw0 = 0, _pitch0 = 0, _front = 0, _back = 0;
  bool _switched = false;

  bool get running => controller.isAnimating;

  void dispose() {
    if (running) _finish();
    controller.dispose();
  }

  static double _smooth(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return t * t * (3 - 2 * t);
  }

  /// Starts swapping to lens [lens]; with [animate] false it just changes.
  void start(int lens, {bool animate = true}) {
    if (running || lens == engine.lens.value) return;
    if (!animate) {
      engine.lens.value = lens;
      engine.hero.markChanged();
      Haptics.confirm();
      return;
    }
    _to = lens;
    _switched = false;
    final hero = engine.hero;
    _yaw0 = hero.yaw;
    _pitch0 = hero.pitch;
    // The nearest angle that shows the camera at three-quarters, lens
    // toward you, and the moment one turn later when its back is to you.
    var d = (BootSequence.yaw - _yaw0) % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    _front = _yaw0 + d;
    _back = _front + math.pi - BootSequence.yaw;
    engine.swapping.value = true;
    Haptics.tick();
    controller.forward(from: 0);
  }

  void _tick() {
    final t = controller.value;
    final face = _smooth(t / 0.26); // turn to face you, unscrew
    final turn = Curves.easeInOutCubic.transform(
      ((t - 0.26) / 0.48).clamp(0.0, 1.0),
    ); // one full turn
    final home = _smooth((t - 0.74) / 0.26); // screw the new one on
    final yaw = _yaw0 + (_front - _yaw0) * face + turn * 2 * math.pi;
    if (!_switched && yaw >= _back) {
      // Its back is to you: exchange the lens, in the same unscrewed pose.
      _switched = true;
      engine.renderer
        ..lensShift = 0
        ..lensTwist = 0;
      engine.lens.value = _to;
    }
    final out = face * (1 - home);
    engine.renderer
      ..lensShift = travel * out
      ..lensTwist = unscrew * out;
    engine.hero
      ..yaw = yaw
      ..pitch = _pitch0 + (BootSequence.pitch - _pitch0) * face
      ..markChanged();
  }

  void _finish() {
    if (!_switched) engine.lens.value = _to;
    engine.renderer
      ..lensShift = 0
      ..lensTwist = 0;
    // Leave the angle in the usual range so the readout stays sensible.
    engine.hero
      ..yaw = engine.hero.yaw % (2 * math.pi)
      ..markChanged();
    engine.swapping.value = false;
    Haptics.confirm();
  }
}
