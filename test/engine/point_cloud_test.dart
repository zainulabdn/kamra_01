import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/lcd.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/mesh.dart';
import 'package:kamra_01/engine/point_cloud.dart';

void main() {
  final model = buildKamra01();
  PointCloud cloud({int count = 6000, int seed = 7}) =>
      PointCloud(model, count: count, seed: seed, wordmark: 'KAMRA');

  test('sampling is deterministic for a seed and changes with it', () {
    final a = cloud(), b = cloud(), c = cloud(seed: 8);
    a.poseProduct(yaw: 0, pitch: 0);
    b.poseProduct(yaw: 0, pitch: 0);
    c.poseProduct(yaw: 0, pitch: 0);
    expect(a.product, b.product);
    expect(a.wordmark, b.wordmark);
    expect(a.scatter, b.scatter);
    expect(a.product, isNot(c.product));
  });

  test('every point lies on the surface of the part it belongs to', () {
    final c = cloud(count: 3000)..poseProduct(yaw: 0, pitch: 0);
    // With no rotation, product is the model-space position.
    for (var i = 0; i < c.count; i++) {
      final p = model.parts[c.part[i]];
      final x = c.product[i * 3], y = c.product[i * 3 + 1];
      final z = c.product[i * 3 + 2];
      // Distance to the nearest triangle plane of that part, among triangles
      // whose bounding box contains the point.
      var best = double.infinity;
      final pos = model.positions, idx = model.indices;
      for (var k = p.iStart; k < p.iStart + p.iCount; k += 3) {
        final a = idx[k] * 3, b = idx[k + 1] * 3, cc = idx[k + 2] * 3;
        const pad = 1e-3;
        if (x < math.min(pos[a], math.min(pos[b], pos[cc])) - pad ||
            x > math.max(pos[a], math.max(pos[b], pos[cc])) + pad ||
            y < math.min(pos[a + 1], math.min(pos[b + 1], pos[cc + 1])) - pad ||
            y > math.max(pos[a + 1], math.max(pos[b + 1], pos[cc + 1])) + pad ||
            z < math.min(pos[a + 2], math.min(pos[b + 2], pos[cc + 2])) - pad ||
            z > math.max(pos[a + 2], math.max(pos[b + 2], pos[cc + 2])) + pad) {
          continue;
        }
        final ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1];
        final uz = pos[b + 2] - pos[a + 2];
        final vx = pos[cc] - pos[a], vy = pos[cc + 1] - pos[a + 1];
        final vz = pos[cc + 2] - pos[a + 2];
        final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz;
        final nz = ux * vy - uy * vx;
        final d =
            ((x - pos[a]) * nx + (y - pos[a + 1]) * ny + (z - pos[a + 2]) * nz)
                .abs() /
            math.sqrt(nx * nx + ny * ny + nz * nz);
        if (d < best) best = d;
      }
      expect(best, lessThan(1e-2), reason: 'point $i on ${p.name}');
    }
  });

  test('points follow surface area times density', () {
    final c = cloud(count: 20000);
    double area(Part p) {
      var total = 0.0;
      final pos = p.mesh.positions, idx = p.mesh.indices;
      for (var k = 0; k < idx.length; k += 3) {
        final a = idx[k] * 3, b = idx[k + 1] * 3, cc = idx[k + 2] * 3;
        final ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1];
        final uz = pos[b + 2] - pos[a + 2];
        final vx = pos[cc] - pos[a], vy = pos[cc + 1] - pos[a + 1];
        final vz = pos[cc + 2] - pos[a + 2];
        final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz;
        final nz = ux * vy - uy * vx;
        total += 0.5 * math.sqrt(nx * nx + ny * ny + nz * nz);
      }
      return total;
    }

    final weights = [for (final p in model.parts) area(p) * p.density];
    final total = weights.reduce((a, b) => a + b);
    final counts = List.filled(model.parts.length, 0);
    for (var i = 0; i < c.count; i++) {
      counts[c.part[i]]++;
    }
    for (var i = 0; i < model.parts.length; i++) {
      final expected = c.count * weights[i] / total;
      // Within 5 standard deviations of a binomial draw, plus a little.
      expect(
        (counts[i] - expected).abs(),
        lessThan(5 * math.sqrt(expected) + 6),
        reason: model.parts[i].name,
      );
    }
    // The amber accent parts are the only ones tagged as accent.
    for (var i = 0; i < c.count; i++) {
      final name = model.parts[c.part[i]].name;
      expect(
        c.accent[i] == 1,
        name == 'accent ring' || name == 'shutter button',
        reason: name,
      );
    }
  });

  test('the wordmark is the requested width, flat, and inside its letters', () {
    final c = PointCloud(
      model,
      count: 8000,
      wordmark: 'KAMRA',
      wordmarkWidth: 150,
    );
    var x0 = double.infinity, x1 = -double.infinity;
    var y0 = double.infinity, y1 = -double.infinity;
    for (var i = 0; i < c.count; i++) {
      x0 = math.min(x0, c.wordmark[i * 3]);
      x1 = math.max(x1, c.wordmark[i * 3]);
      y0 = math.min(y0, c.wordmark[i * 3 + 1]);
      y1 = math.max(y1, c.wordmark[i * 3 + 1]);
      expect(c.wordmark[i * 3 + 2].abs(), lessThanOrEqualTo(3));
    }
    expect(x1 - x0, closeTo(150, 1.5));
    expect((x0 + x1) / 2, closeTo(0, 1));
    // One cell tall at most (none of these letters has a bottom bar, so the
    // lettering stops a little short of the bottom of the cell).
    final cell =
        150 / (5 * Lcd.advance - (Lcd.advance - Lcd.cellWidth - Lcd.slant));
    expect(y1, closeTo(cell / 2, 0.5));
    expect(y0, greaterThanOrEqualTo(-cell / 2));
    // Five letters, 4 gaps: no point may fall in the gap between cells.
    final line = 5 * Lcd.advance - (Lcd.advance - Lcd.cellWidth - Lcd.slant);
    final unit = 150 / line;
    for (var i = 0; i < c.count; i++) {
      final cell = (c.wordmark[i * 3] + 75) / unit;
      final within = cell - (cell / Lcd.advance).floor() * Lcd.advance;
      expect(within, lessThanOrEqualTo(Lcd.cellWidth + Lcd.slant + 1e-3));
    }
  });

  test('springs carry every point from one shape to the other', () {
    final c = cloud(count: 2000)..poseProduct(yaw: 0.5, pitch: 0.2);
    c.snap(c.scatter);
    var t = 0.0;
    for (var n = 0; n < 240; n++) {
      t += 1 / 60;
      c.step(1 / 60, c.scatter, c.wordmark, t);
    }
    for (var i = 0; i < c.position.length; i++) {
      expect(c.position[i], closeTo(c.wordmark[i], 0.05));
      expect(c.velocity[i].abs(), lessThan(0.5));
    }
    // Delayed start: just after t = 0 only some points have left.
    c.snap(c.scatter);
    c.step(1 / 60, c.scatter, c.wordmark, 0.1, delaySpan: 0.4);
    var moved = 0;
    for (var i = 0; i < c.count; i++) {
      if (c.velocity[i * 3] != 0) moved++;
    }
    expect(moved, inInclusiveRange(c.count * 0.15, c.count * 0.35));
    // A burst throws points away from the centre.
    c.snap(c.wordmark);
    c.kick(400);
    for (var i = 0; i < c.count; i++) {
      final dot =
          c.position[i * 3] * c.velocity[i * 3] +
          c.position[i * 3 + 1] * c.velocity[i * 3 + 1];
      expect(dot, greaterThanOrEqualTo(0));
    }
  });

  test('posed product matches the solid renderer transform', () {
    final c = cloud(count: 500);
    final pr = Projector()..setPose(0.7, -0.3);
    final out = Float32List(3);
    c.poseProduct(yaw: 0, pitch: 0);
    final rest = Float32List.fromList(c.product);
    c.poseProduct(yaw: 0.7, pitch: -0.3, explode: 0.5, pivotZ: 20);
    for (var i = 0; i < c.count; i++) {
      final lift = model.parts[c.part[i]].explode * 0.5 - 20;
      pr
        ..cx = 0
        ..cy = 0
        ..scale = 1
        ..project(rest[i * 3], rest[i * 3 + 1], rest[i * 3 + 2] + lift, out, 0);
      expect(c.product[i * 3 + 2], closeTo(out[2], 1e-3));
    }
  });

  test('projects every visible point into exactly one bucket and draws', () {
    final c = cloud(count: 5000)..poseProduct(yaw: 0.5, pitch: 0.2);
    c.snap(c.product);
    c.project(cx: 200, cy: 400, scale: 2);
    expect(c.drawn, c.count);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    c.draw(canvas);
    c.draw(canvas, opacity: 0.4, size: 1.5);
    c.draw(canvas, opacity: 0);
    recorder.endRecording().dispose();
    // Points at or behind the eye are left out.
    c.position[2] = 500;
    c.project(cx: 200, cy: 400, scale: 2);
    expect(c.drawn, c.count - 1);
  });
}
