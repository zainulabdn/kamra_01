import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/motion/inertia.dart';

void main() {
  const deg = math.pi / 180;

  /// Runs the spin until it rests; returns how many seconds that took.
  double settle(Spin spin, {double dt = 1 / 60}) {
    var t = 0.0;
    while (spin.tick(dt)) {
      t += dt;
      expect(t, lessThan(20), reason: 'never came to rest');
    }
    return t;
  }

  test('follows the finger exactly and clamps pitch to 25 degrees', () {
    final spin = Spin()..begin();
    spin.drag(0.4, 0.1);
    spin.drag(-0.1, 0.1);
    expect(spin.yaw, closeTo(0.3, 1e-12));
    expect(spin.pitch, closeTo(0.2, 1e-12));
    spin.drag(0, 5);
    expect(spin.pitch, Spin.maxPitch);
    spin.drag(0, -50);
    expect(spin.pitch, -Spin.maxPitch);
    expect(Spin.maxPitch, closeTo(25 * deg, 1e-12));
    // Yaw has no limit.
    spin.drag(100, 0);
    expect(spin.yaw, closeTo(100.3, 1e-9));
  });

  test('a fling coasts, slows down, and comes to rest on a detent', () {
    final spin = Spin()..begin();
    spin.release(8);
    var last = spin.velocity, coasted = 0.0;
    while (spin.velocity.abs() >= Spin.captureSpeed) {
      final before = spin.yaw;
      expect(spin.tick(1 / 120), isTrue);
      coasted += spin.yaw - before;
      expect(spin.velocity, lessThan(last));
      last = spin.velocity;
    }
    // Exponential friction: distance = (v0 - v1) / friction.
    expect(coasted, closeTo((8 - Spin.captureSpeed) / Spin.friction, 0.08));
    settle(spin);
    expect(spin.velocity, 0);
    expect(spin.moving, isFalse);
    final detents = spin.yaw / Spin.detent;
    expect(detents, closeTo(detents.roundToDouble(), 1e-9));
    // It went roughly as far as the coast, not back to the start.
    expect(spin.yaw, greaterThan(coasted - Spin.detent));
  });

  test('ends on the same detent at 60 and 120 frames a second', () {
    double run(double dt) {
      final spin = Spin()
        ..begin()
        ..release(5.3);
      settle(spin, dt: dt);
      return spin.yaw;
    }

    expect(run(1 / 60), closeTo(run(1 / 120), 1e-9));
  });

  test('fling speed is capped', () {
    final spin = Spin()
      ..begin()
      ..release(500);
    expect(spin.velocity, Spin.maxSpeed);
    spin.release(-500);
    expect(spin.velocity, -Spin.maxSpeed);
  });

  test('fires once per detent passed, in either direction', () {
    var ticks = 0;
    final spin = Spin(onDetent: () => ticks++)..begin();
    // One full turn in small steps: 12 detents of 30 degrees.
    for (var i = 0; i < 360; i++) {
      spin.drag(deg, 0);
    }
    expect(ticks, 12);
    for (var i = 0; i < 360; i++) {
      spin.drag(-deg, 0);
    }
    expect(ticks, 24);
    // Wobbling inside one detent's catchment is silent.
    for (var i = 0; i < 50; i++) {
      spin.drag(i.isEven ? 10 * deg : -10 * deg, 0);
    }
    expect(ticks, 24);
    // Setting the yaw directly (arriving from another screen) is silent too.
    spin.yaw = 2;
    expect(ticks, 24);
  });

  test('released between detents, it settles into the nearest one', () {
    for (final (start, end) in [(10.0, 0.0), (20.0, 30.0), (-44.0, -30.0)]) {
      final spin = Spin()..begin();
      spin.drag(start * deg, 0);
      spin.release(0);
      expect(spin.moving, isTrue);
      final seconds = settle(spin);
      expect(spin.yaw, closeTo(end * deg, 1e-9), reason: '$start');
      expect(seconds, lessThan(1.2));
    }
  });

  test('nudge turns by whole detents', () {
    var ticks = 0;
    final spin = Spin(onDetent: () => ticks++)..yaw = 7 * deg;
    spin.nudge(1);
    settle(spin);
    expect(spin.yaw, closeTo(30 * deg, 1e-9));
    spin
      ..nudge(-1)
      ..nudge(-1);
    settle(spin);
    expect(spin.yaw, closeTo(-30 * deg, 1e-9));
    expect(ticks, 3);
  });
}
