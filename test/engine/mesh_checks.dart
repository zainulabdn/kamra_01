import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/mesh.dart';

/// Every triangle has area and winds counter-clockwise when seen from the
/// side its vertex normals point to.
void expectConsistentWinding(Mesh m, {String? reason}) {
  final p = m.positions, n = m.normals, idx = m.indices;
  for (var t = 0; t < idx.length; t += 3) {
    final a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
    final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
    final vx = p[c] - p[a], vy = p[c + 1] - p[a + 1], vz = p[c + 2] - p[a + 2];
    final gx = uy * vz - uz * vy,
        gy = uz * vx - ux * vz,
        gz = ux * vy - uy * vx;
    expect(gx * gx + gy * gy + gz * gz, greaterThan(0), reason: reason);
    final d =
        gx * (n[a] + n[b] + n[c]) +
        gy * (n[a + 1] + n[b + 1] + n[c + 1]) +
        gz * (n[a + 2] + n[b + 2] + n[c + 2]);
    expect(d, greaterThan(0), reason: reason);
  }
}

/// All normals are unit length.
void expectUnitNormals(Mesh m, {String? reason}) {
  final n = m.normals;
  for (var i = 0; i < n.length; i += 3) {
    final l = n[i] * n[i] + n[i + 1] * n[i + 1] + n[i + 2] * n[i + 2];
    expect(l, closeTo(1, 1e-3), reason: reason);
  }
}

/// Min and max of one coordinate (0 = x, 1 = y, 2 = z).
(double, double) extent(Mesh m, int axis) {
  var lo = double.infinity, hi = -double.infinity;
  for (var i = axis; i < m.positions.length; i += 3) {
    final v = m.positions[i];
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  return (lo, hi);
}
