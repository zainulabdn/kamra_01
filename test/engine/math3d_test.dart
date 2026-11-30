import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/math3d.dart';

void main() {
  final out = Float32List(3);
  Projector projector() => Projector()
    ..distance = 400
    ..cx = 100
    ..cy = 200
    ..scale = 2;

  test('the origin lands on the screen centre', () {
    final p = projector()..setPose(0.7, -0.3);
    p.project(0, 0, 0, out, 0);
    expect(out[0], closeTo(100, 1e-4));
    expect(out[1], closeTo(200, 1e-4));
    expect(out[2], closeTo(0, 1e-4));
  });

  test('+X goes right and +Y goes up the screen', () {
    final p = projector()..setPose(0, 0);
    p.project(10, 0, 0, out, 0);
    expect(out[0], closeTo(120, 1e-4));
    expect(out[1], closeTo(200, 1e-4));
    p.project(0, 10, 0, out, 0);
    expect(out[0], closeTo(100, 1e-4));
    expect(out[1], closeTo(180, 1e-4));
  });

  test('nearer points are magnified by distance / (distance - z)', () {
    final p = projector()..setPose(0, 0);
    p.project(10, 0, 100, out, 0);
    expect(out[0], closeTo(100 + 10 * 2 * (400 / 300), 1e-3));
    expect(out[2], closeTo(100, 1e-4));
    p.project(10, 0, -400, out, 0);
    expect(out[0], closeTo(100 + 10 * 2 * 0.5, 1e-3));
  });

  test('yaw turns the front of the model toward screen right', () {
    final p = projector()..setPose(90 * degrees, 0);
    p.project(0, 0, 10, out, 0);
    expect(out[0], greaterThan(100));
    expect(out[2], closeTo(0, 1e-4));
    // ...and what was on the right moves away from the eye.
    p.project(10, 0, 0, out, 0);
    expect(out[2], closeTo(-10, 1e-4));
  });

  test('the eye position is the inverse rotation of +Z', () {
    final p = projector()..setPose(0, 0);
    expect([p.eyeX, p.eyeY, p.eyeZ], [0, 0, 400]);
    p.setPose(0, 20 * degrees);
    expect(p.eyeY, greaterThan(0), reason: 'positive pitch looks from above');
    p.setPose(180 * degrees, 0);
    expect(p.eyeZ, closeTo(-400, 1e-9));
    // A point at the eye position projects straight down the view axis.
    p.setPose(1.1, 0.4);
    p.project(p.eyeX / 2, p.eyeY / 2, p.eyeZ / 2, out, 0);
    expect(out[0], closeTo(100, 1e-3));
    expect(out[1], closeTo(200, 1e-3));
    expect(out[2], closeTo(200, 1e-3));
  });
}
