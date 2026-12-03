// Rotation with weight.
//
// While a finger is down the model follows it exactly. On release the spin
// carries on and friction slows it, like a turntable. Once it is slow enough
// a soft spring pulls it into the nearest detent (every 30 degrees), and each
// time it passes from one detent's catchment into the next a callback fires,
// which is where the haptic tick comes from. Plain numbers, no allocation.

import 'dart:math' as math;

class Spin {
  Spin({this.onDetent});

  /// Called each time the model drops into the catchment of a new detent.
  void Function()? onDetent;

  static const double detent = 30 * math.pi / 180;
  static const double maxPitch = 25 * math.pi / 180;

  /// Fraction of speed lost per second while coasting (exponential decay).
  static const double friction = 2.4;

  /// Top speed after a fling, radians per second.
  static const double maxSpeed = 14;

  /// Below this speed the nearest detent takes over.
  static const double captureSpeed = 1.3;
  static const double _stiffness = 70, _damping = 13;

  double _yaw = 0;
  double pitch = 0;

  /// Radians per second.
  double velocity = 0;
  bool dragging = false;
  int _cell = 0;
  double? _goal;

  /// Unlimited: it keeps counting past a full turn.
  double get yaw => _yaw;

  /// Sets the yaw without it counting as passing detents.
  set yaw(double value) {
    _yaw = value;
    _cell = (value / detent).round();
  }

  /// True while there is still movement to animate.
  bool get moving =>
      dragging || velocity != 0 || _goal != null || _yaw != _cell * detent;

  void _move(double to) {
    _yaw = to;
    final cell = (to / detent).round();
    if (cell != _cell) {
      _cell = cell;
      onDetent?.call();
    }
  }

  /// A finger has landed: stop coasting and follow it.
  void begin() {
    dragging = true;
    velocity = 0;
    _goal = null;
  }

  /// The finger moved by this much, already converted to radians.
  void drag(double dYaw, double dPitch) {
    _move(_yaw + dYaw);
    final p = pitch + dPitch;
    pitch = p < -maxPitch ? -maxPitch : (p > maxPitch ? maxPitch : p);
  }

  /// The finger lifted while moving at [radiansPerSecond].
  void release(double radiansPerSecond) {
    dragging = false;
    velocity = radiansPerSecond < -maxSpeed
        ? -maxSpeed
        : (radiansPerSecond > maxSpeed ? maxSpeed : radiansPerSecond);
  }

  /// Turns by [steps] detents from the nearest one (accessibility actions).
  void nudge(int steps) {
    dragging = false;
    _goal = ((_goal ?? _yaw) / detent).round() * detent + steps * detent;
  }

  /// Advances the simulation. Returns false once everything is at rest.
  bool tick(double dt) {
    if (dragging) return true;
    final goal = _goal;
    if (goal == null) velocity *= math.exp(-friction * dt);
    if (goal != null || velocity.abs() < captureSpeed) {
      final target = goal ?? (_yaw / detent).round() * detent;
      velocity += (_stiffness * (target - _yaw) - _damping * velocity) * dt;
      _move(_yaw + velocity * dt);
      if (velocity.abs() < 0.02 && (target - _yaw).abs() < 0.0015) {
        _move(target);
        velocity = 0;
        _goal = null;
        return false;
      }
      return true;
    }
    _move(_yaw + velocity * dt);
    return true;
  }
}
