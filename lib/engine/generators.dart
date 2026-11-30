// Procedural geometry. No model files: every shape is generated at startup.
//
// lathe() revolves a 2D outline around the lens axis, which covers barrels,
// rings, glass and dials. roundedBox() inflates a box by a sphere, which
// covers the body. Everything is built so triangles face outward, and in an
// order that is safe to draw without a depth buffer.

import 'dart:math' as math;

import 'mesh.dart';

const double _tau = math.pi * 2;

/// Revolves [profile] (pairs of radius, z) around the Z axis.
///
/// The outward normal of a profile segment is (dz, -dr): walk an outer wall
/// from back to front, a front face from rim to axis, an inner wall from
/// front to back. With [smooth] false every segment is flat along the profile
/// (crisp edges, 2 x segments vertices per profile segment); with [smooth]
/// true neighbouring segments share vertices and normals (curved glass).
Mesh lathe(List<double> profile, {int segments = 48, bool smooth = false}) {
  final n = profile.length ~/ 2;
  var rMax = 1e-9;
  for (var i = 0; i < n; i++) {
    rMax = math.max(rMax, profile[i * 2]);
  }
  final b = MeshBuilder();

  // Unit normal of each profile segment as (radial, axial).
  final nr = List<double>.filled(n - 1, 0), nz = List<double>.filled(n - 1, 0);
  for (var i = 0; i < n - 1; i++) {
    final dr = profile[i * 2 + 2] - profile[i * 2];
    final dz = profile[i * 2 + 3] - profile[i * 2 + 1];
    final len = math.sqrt(dr * dr + dz * dz);
    nr[i] = len == 0 ? 0 : dz / len;
    nz[i] = len == 0 ? 0 : -dr / len;
  }

  if (!smooth) {
    for (var i = 0; i < n - 1; i++) {
      final r0 = profile[i * 2], z0 = profile[i * 2 + 1];
      final r1 = profile[i * 2 + 2], z1 = profile[i * 2 + 3];
      final base = b.vertexCount;
      for (var j = 0; j < segments; j++) {
        final a = _tau * j / segments;
        final c = math.cos(a), s = math.sin(a);
        b.vertex(r0 * c, r0 * s, z0, nr[i] * c, nr[i] * s, nz[i], r0 / rMax);
        b.vertex(r1 * c, r1 * s, z1, nr[i] * c, nr[i] * s, nz[i], r1 / rMax);
      }
      for (var j = 0; j < segments; j++) {
        final k = (j + 1) % segments;
        b.quad(base + 2 * j, base + 2 * k, base + 2 * k + 1, base + 2 * j + 1);
      }
    }
    return b.build();
  }

  for (var i = 0; i < n; i++) {
    final r = profile[i * 2], z = profile[i * 2 + 1];
    var pr = 0.0, pz = 0.0;
    if (i > 0) {
      pr += nr[i - 1];
      pz += nz[i - 1];
    }
    if (i < n - 1) {
      pr += nr[i];
      pz += nz[i];
    }
    if (r == 0) pr = 0; // on the axis the normal can only point along it
    final len = math.sqrt(pr * pr + pz * pz);
    pr /= len;
    pz /= len;
    for (var j = 0; j < segments; j++) {
      final a = _tau * j / segments;
      final c = math.cos(a), s = math.sin(a);
      b.vertex(r * c, r * s, z, pr * c, pr * s, pz, r / rMax);
    }
  }
  for (var i = 0; i < n - 1; i++) {
    for (var j = 0; j < segments; j++) {
      final k = (j + 1) % segments;
      b.quad(
        i * segments + j,
        i * segments + k,
        (i + 1) * segments + k,
        (i + 1) * segments + j,
      );
    }
  }
  return b.build();
}

/// A box of size [w] x [h] x [d] centred on the origin. Every edge is
/// rounded by [radius]; the four vertical edges can take a larger
/// [cornerRadius] so the body gets the rounded ends of a rangefinder.
/// [k] and [kCorner] are the steps across a fillet and around a corner.
///
/// It is a latitude/longitude sphere (a torus when the two radii differ)
/// whose vertices are pushed out to the corners of an inner box, so the flat
/// faces, fillets and corners all come out of one grid with smooth normals.
Mesh roundedBox(
  double w,
  double h,
  double d,
  double radius, {
  double? cornerRadius,
  int k = 3,
  int? kCorner,
}) {
  final cr = cornerRadius ?? radius;
  final kc = kCorner ?? k;
  final b = MeshBuilder();
  final hx = w / 2 - cr, hy = h / 2 - radius, hz = d / 2 - cr;
  const quadSx = [1.0, -1.0, -1.0, 1.0];
  const quadSz = [1.0, 1.0, -1.0, -1.0];
  final rings = 2 * (k + 1), cols = 4 * (kc + 1);
  for (var ring = 0; ring < rings; ring++) {
    final top = ring <= k;
    final lat = top
        ? (math.pi / 2) * (1 - ring / k)
        : -(math.pi / 2) * ((ring - k - 1) / k);
    final cl = math.cos(lat), sl = math.sin(lat);
    final reach = (cr - radius) + radius * cl;
    for (var q = 0; q < 4; q++) {
      for (var j = 0; j <= kc; j++) {
        final lon = (q + j / kc) * math.pi / 2;
        final c = math.cos(lon), s = math.sin(lon);
        b.vertex(
          quadSx[q] * hx + reach * c,
          (top ? hy : -hy) + radius * sl,
          quadSz[q] * hz + reach * s,
          cl * c,
          sl,
          cl * s,
        );
      }
    }
  }
  for (var ring = 0; ring < rings - 1; ring++) {
    for (var c = 0; c < cols; c++) {
      final c2 = (c + 1) % cols;
      b.quad(
        ring * cols + c,
        ring * cols + c2,
        (ring + 1) * cols + c2,
        (ring + 1) * cols + c,
      );
    }
  }
  // Flat top and bottom faces: a fan from the centre to each pole ring.
  final last = (rings - 1) * cols;
  final topCentre = b.vertex(0, h / 2, 0, 0, 1, 0);
  final bottomCentre = b.vertex(0, -h / 2, 0, 0, -1, 0);
  for (var c = 0; c < cols; c++) {
    final c2 = (c + 1) % cols;
    b.tri(topCentre, c, c2);
    b.tri(bottomCentre, last + c, last + c2);
  }
  return b.build();
}

/// A ring with a rectangular, chamfered cross-section around the Z axis.
///
/// Returned as two meshes because they are drawn at different times: the
/// inside wall first, then whatever is inside the ring, then the hull.
/// With [knurl] the outer wall carries a knurled band between `from` and
/// `to` (see [knurledBand]); the hull stays convex.
({Mesh hull, Mesh inner}) ring({
  required double rIn,
  required double rOut,
  required double z0,
  required double z1,
  double? rOutFront,
  double chamfer = 0.4,
  int segments = 48,
  ({double from, double to, int teeth})? knurl,
}) {
  final rf = rOutFront ?? rOut;
  final Mesh hull;
  if (knurl == null) {
    hull = lathe([
      rIn, z0, //
      rOut - chamfer, z0,
      rOut, z0 + chamfer,
      rf, z1 - chamfer,
      rf - chamfer, z1,
      rIn, z1,
    ], segments: segments);
  } else {
    assert(rf == rOut, 'a knurled ring cannot taper');
    hull = Mesh.merge([
      lathe([
        rIn, z0, //
        rOut - chamfer, z0,
        rOut, z0 + chamfer,
        rOut, knurl.from,
      ], segments: segments),
      knurledBand(
        radius: rOut,
        z0: knurl.from,
        z1: knurl.to,
        teeth: knurl.teeth,
      ),
      lathe([
        rOut, knurl.to, //
        rOut, z1 - chamfer,
        rOut - chamfer, z1,
        rIn, z1,
      ], segments: segments),
    ]);
  }
  return (hull: hull, inner: lathe([rIn, z1, rIn, z0], segments: segments));
}

/// A flat disc at height [z] facing +Z.
Mesh disc(double radius, double z, {int rings = 2, int segments = 48}) {
  final profile = <double>[];
  for (var i = 0; i <= rings; i++) {
    profile
      ..add(radius * (1 - i / rings))
      ..add(z);
  }
  return lathe(profile, segments: segments);
}

/// The grip texture of a focus ring or dial, done with light instead of
/// geometry. The band is a plain cylinder wall cut into 2 x [teeth] flat
/// strips whose normals lean alternately left and right by [tilt] radians,
/// so the light picks out stripes that sweep past as the ring turns.
///
/// Real teeth would make the ring non-convex, and a ring that is not convex
/// cannot be drawn in a correct order without a depth buffer.
Mesh knurledBand({
  required double radius,
  required double z0,
  required double z1,
  required int teeth,
  double tilt = 0.42,
}) {
  final b = MeshBuilder();
  final facets = teeth * 2;
  for (var f = 0; f < facets; f++) {
    final a0 = _tau * f / facets, a1 = _tau * (f + 1) / facets;
    final x0 = radius * math.cos(a0), y0 = radius * math.sin(a0);
    final x1 = radius * math.cos(a1), y1 = radius * math.sin(a1);
    final lean = (a0 + a1) / 2 + (f.isEven ? tilt : -tilt);
    final nx = math.cos(lean), ny = math.sin(lean);
    final v = b.vertex(x0, y0, z0, nx, ny, 0);
    b.vertex(x1, y1, z0, nx, ny, 0);
    b.vertex(x1, y1, z1, nx, ny, 0);
    b.vertex(x0, y0, z1, nx, ny, 0);
    b.quad(v, v + 1, v + 2, v + 3);
  }
  return b.build();
}

/// One leaf of the iris diaphragm, flat at height [z], facing +Z.
///
/// The aperture is a regular polygon with [count] sides. Leaf i runs along
/// side i, extended backwards to the outer circle, so that drawing the leaves
/// in order gives the swirl of a real diaphragm. [patch] returns only the
/// leading tip of the leaf: draw leaf 0's patch last to close the cycle.
Mesh irisBlade(
  int index, {
  int count = 9,
  required double outer,
  required double aperture,
  double z = 0,
  bool patch = false,
}) {
  final a0 = _tau * index / count, a1 = _tau * (index + 1) / count;
  final p0x = aperture * math.cos(a0), p0y = aperture * math.sin(a0);
  final p1x = aperture * math.cos(a1), p1y = aperture * math.sin(a1);
  // Extend the edge backwards from P0 until it meets the outer circle.
  var ux = p0x - p1x, uy = p0y - p1y;
  final ul = math.sqrt(ux * ux + uy * uy);
  ux /= ul;
  uy /= ul;
  final pu = p0x * ux + p0y * uy;
  final t = -pu + math.sqrt(pu * pu - (aperture * aperture - outer * outer));
  final bx = p0x + t * ux, by = p0y + t * uy;
  final arcStart = patch ? a0 : a1;
  var arcEnd = math.atan2(by, bx);
  while (arcEnd > arcStart) {
    arcEnd -= _tau;
  }
  while (arcEnd < arcStart - _tau) {
    arcEnd += _tau;
  }
  // Tilt each leaf slightly so neighbouring leaves catch the light apart.
  final am = (a0 + a1) / 2;
  var nx = -0.28 * math.sin(am), ny = 0.28 * math.cos(am), nz = 1.0;
  final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
  nx /= nl;
  ny /= nl;
  nz /= nl;

  final b = MeshBuilder();
  const arcSteps = 4;
  for (var i = 0; i <= arcSteps; i++) {
    final a = arcStart + (arcEnd - arcStart) * i / arcSteps;
    b.vertex(outer * math.cos(a), outer * math.sin(a), z, nx, ny, nz);
  }
  b.vertex(p0x, p0y, z, nx, ny, nz);
  if (!patch) b.vertex(p1x, p1y, z, nx, ny, nz);
  for (var i = 1; i < b.vertexCount - 1; i++) {
    b.tri(0, i, i + 1);
  }
  return b.build();
}

/// A complete iris: [count] leaves, the closing patch, and a back side.
Mesh iris({
  int count = 9,
  required double outer,
  required double aperture,
  double z = 0,
}) {
  final front = Mesh.merge([
    for (var i = 0; i < count; i++)
      irisBlade(i, count: count, outer: outer, aperture: aperture, z: z),
    irisBlade(
      0,
      count: count,
      outer: outer,
      aperture: aperture,
      z: z,
      patch: true,
    ),
  ]);
  return Mesh.merge([front.flipped(), front]);
}

/// A glass element. [zBack]..[zFront] is the rim; [sagFront] and [sagBack]
/// are how far each face bulges at the centre (negative = concave).
/// `aux` is 0 at the centre and 1 at the rim, used to tint the edge.
Mesh lensElement({
  required double radius,
  required double zFront,
  required double zBack,
  required double sagFront,
  required double sagBack,
  int rings = 3,
  int segments = 40,
}) {
  final front = <double>[], back = <double>[];
  for (var i = 0; i <= rings; i++) {
    final f = 1 - i / rings; // rim -> axis
    front
      ..add(radius * f)
      ..add(zFront + sagFront * (1 - f * f));
    final g = i / rings; // axis -> rim
    back
      ..add(radius * g)
      ..add(zBack - sagBack * (1 - g * g));
  }
  final rim = lathe([radius, zBack, radius, zFront], segments: segments);
  rim.aux.fillRange(0, rim.aux.length, 1);
  // Faces first, rim last: the rim is on the outside of a concave element.
  return Mesh.merge([
    lathe(front, segments: segments, smooth: true),
    lathe(back, segments: segments, smooth: true),
    rim,
  ]);
}
