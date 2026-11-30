import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/generators.dart';
import 'package:kamra_01/engine/mesh.dart';

import 'mesh_checks.dart';

void main() {
  group('lathe', () {
    // A closed cylinder: back cap, wall, front cap.
    const cylinder = <double>[0, 0, 1, 0, 1, 2, 0, 2];

    test('flat: 2 x segments vertices per profile segment', () {
      for (final segments in [8, 24, 48]) {
        final m = lathe(cylinder, segments: segments);
        expect(m.vertexCount, 2 * segments * 3);
        // The wall is 2 triangles per step, each cap only 1 (the other
        // collapses onto the axis and is dropped).
        expect(m.triangleCount, 4 * segments);
      }
    });

    test('smooth: one ring of vertices per profile point', () {
      const segments = 20;
      // Dome from the rim to the axis: 3 profile segments, last one touches
      // the axis.
      final m = lathe(
        [3, 0, 2, 0.5, 1, 0.8, 0, 1],
        segments: segments,
        smooth: true,
      );
      expect(m.vertexCount, 4 * segments);
      expect(m.triangleCount, 2 * segments * 3 - segments);
    });

    test('faces point outward', () {
      final m = lathe(cylinder, segments: 16);
      expectConsistentWinding(m);
      expectUnitNormals(m);
      // Wall normals are radial, cap normals are axial.
      final p = m.positions, n = m.normals;
      for (var i = 0; i < p.length; i += 3) {
        final radial = p[i] * n[i] + p[i + 1] * n[i + 1];
        expect(radial, greaterThanOrEqualTo(-1e-6));
        if (n[i + 2].abs() > 0.5) {
          expect(n[i + 2] > 0, p[i + 2] > 1, reason: 'cap faces away');
        }
      }
    });

    test('aux is the radius as a fraction of the widest point', () {
      final m = lathe([2, 0, 4, 1], segments: 8);
      expect(m.aux.reduce((a, b) => a < b ? a : b), closeTo(0.5, 1e-6));
      expect(m.aux.reduce((a, b) => a > b ? a : b), closeTo(1, 1e-6));
    });
  });

  group('roundedBox', () {
    test('fills exactly its box and is closed and outward-facing', () {
      for (final (m, w, h, d) in [
        (roundedBox(10, 6, 4, 1), 10.0, 6.0, 4.0),
        (
          roundedBox(134, 60, 30, 2, cornerRadius: 12, k: 2, kCorner: 6),
          134.0,
          60.0,
          30.0,
        ),
      ]) {
        final (x0, x1) = extent(m, 0);
        final (y0, y1) = extent(m, 1);
        final (z0, z1) = extent(m, 2);
        expect(x1 - x0, closeTo(w, 1e-4));
        expect(y1 - y0, closeTo(h, 1e-4));
        expect(z1 - z0, closeTo(d, 1e-4));
        expectConsistentWinding(m);
        expectUnitNormals(m);
        // Convex and centred: every face looks away from the centre.
        final p = m.positions, idx = m.indices;
        for (var t = 0; t < idx.length; t += 3) {
          final a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
          final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1];
          final uz = p[b + 2] - p[a + 2];
          final vx = p[c] - p[a], vy = p[c + 1] - p[a + 1];
          final vz = p[c + 2] - p[a + 2];
          final d =
              (uy * vz - uz * vy) * (p[a] + p[b] + p[c]) +
              (uz * vx - ux * vz) * (p[a + 1] + p[b + 1] + p[c + 1]) +
              (ux * vy - uy * vx) * (p[a + 2] + p[b + 2] + p[c + 2]);
          expect(d, greaterThan(0));
        }
        // Closed surface: every edge is shared by exactly two triangles.
        final edges = <String, int>{};
        String key(int i) =>
            '${p[i * 3].toStringAsFixed(3)},${p[i * 3 + 1].toStringAsFixed(3)},'
            '${p[i * 3 + 2].toStringAsFixed(3)}';
        for (var t = 0; t < idx.length; t += 3) {
          for (var e = 0; e < 3; e++) {
            final a = key(idx[t + e]), b = key(idx[t + (e + 1) % 3]);
            final k = a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';
            edges[k] = (edges[k] ?? 0) + 1;
          }
        }
        expect(edges.values.every((c) => c == 2), isTrue);
      }
    });
  });

  test('ring: hull faces out, inner wall faces the axis', () {
    final r = ring(rIn: 5, rOut: 8, z0: 0, z1: 4);
    expectConsistentWinding(r.hull);
    expectConsistentWinding(r.inner);
    expect(r.hull.vertexCount, 2 * 48 * 5);
    expect(r.hull.triangleCount, 2 * 48 * 5);
    expect(r.inner.triangleCount, 2 * 48);
    final p = r.inner.positions, n = r.inner.normals;
    for (var i = 0; i < p.length; i += 3) {
      expect(p[i] * n[i] + p[i + 1] * n[i + 1], lessThan(0));
    }
  });

  test('disc faces +Z', () {
    final m = disc(6, 2, rings: 2, segments: 12);
    expectConsistentWinding(m);
    expect(m.triangleCount, 12 * 3);
    for (var i = 2; i < m.normals.length; i += 3) {
      expect(m.normals[i], closeTo(1, 1e-6));
    }
  });

  test('knurledBand: a round wall whose normals lean left and right', () {
    final m = knurledBand(radius: 10, z0: 0, z1: 3, teeth: 20);
    expect(m.triangleCount, 20 * 2 * 2);
    expect(m.vertexCount, 20 * 2 * 4);
    expectConsistentWinding(m);
    expectUnitNormals(m);
    final p = m.positions, n = m.normals;
    var left = 0, right = 0;
    for (var i = 0; i < p.length; i += 3) {
      // Every vertex is on the cylinder: the shape itself has no teeth.
      expect(p[i] * p[i] + p[i + 1] * p[i + 1], closeTo(100, 1e-3));
      expect(p[i] * n[i] + p[i + 1] * n[i + 1], greaterThan(0));
      // Sign of (position x normal): which way the normal leans.
      p[i] * n[i + 1] - p[i + 1] * n[i] > 0 ? left++ : right++;
    }
    expect(left, right);
  });

  test('ring with a knurl keeps the outline of the plain ring', () {
    final plain = ring(rIn: 5, rOut: 8, z0: 0, z1: 6);
    final r = ring(
      rIn: 5,
      rOut: 8,
      z0: 0,
      z1: 6,
      knurl: (from: 1.5, to: 4.5, teeth: 16),
    );
    expectConsistentWinding(r.hull);
    expect(extent(r.hull, 2), extent(plain.hull, 2));
    expect(extent(r.hull, 0), extent(plain.hull, 0));
    expect(r.inner.triangleCount, plain.inner.triangleCount);
    expect(r.hull.triangleCount, 2 * 48 * 6 + 16 * 4);
  });

  test('iris: nine leaves, flat, inside the outer circle, open in the '
      'middle', () {
    final blade = irisBlade(0, outer: 18, aperture: 6.5, z: 3);
    expectConsistentWinding(blade);
    final m = iris(outer: 18, aperture: 6.5, z: 3);
    final patch = irisBlade(0, outer: 18, aperture: 6.5, z: 3, patch: true);
    expect(
      m.triangleCount,
      2 * (9 * blade.triangleCount + patch.triangleCount),
    );
    expectConsistentWinding(m);
    final p = m.positions;
    // Inradius of the 9-sided opening.
    final inradius = 6.5 * 0.9396926;
    for (var i = 0; i < p.length; i += 3) {
      final r2 = p[i] * p[i] + p[i + 1] * p[i + 1];
      expect(r2, lessThanOrEqualTo(18 * 18 + 1e-3));
      expect(r2, greaterThanOrEqualTo(inradius * inradius - 1e-3));
      expect(p[i + 2], closeTo(3, 1e-6));
    }
  });

  test('lensElement: faces then rim, rim tagged in aux', () {
    final m = lensElement(
      radius: 10,
      zFront: 2,
      zBack: 0,
      sagFront: 1.5,
      sagBack: -0.5,
      rings: 3,
      segments: 20,
    );
    expectConsistentWinding(m);
    final (z0, z1) = extent(m, 2);
    expect(z1, closeTo(3.5, 1e-5));
    expect(z0, closeTo(0, 1e-5));
    expect(m.triangleCount, 2 * (2 * 20 * 3 - 20) + 2 * 20);
    expect(m.aux.last, 1);
    expect(m.aux.reduce((a, b) => a < b ? a : b), 0);
  });

  test('Mesh.merge keeps triangle order and offsets indices', () {
    final a = disc(1, 0, rings: 1, segments: 6);
    final b = disc(2, 1, rings: 1, segments: 6);
    final m = Mesh.merge([a, b]);
    expect(m.vertexCount, a.vertexCount + b.vertexCount);
    expect(m.triangleCount, a.triangleCount + b.triangleCount);
    expect(m.indices[a.indices.length], b.indices[0] + a.vertexCount);
    expectConsistentWinding(m);
    expectConsistentWinding(m.flipped().flipped());
    expectConsistentWinding(m.zToY());
    expectConsistentWinding(m.yToZ());
    expectConsistentWinding(m.facingBack());
  });
}
