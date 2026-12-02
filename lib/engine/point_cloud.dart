// A cloud of points that can take the shape of the product.
//
// At startup about 15,000 points are placed on the mesh surface (more where
// there is more surface, from a seeded generator so every run is identical).
// Each point also has a place in two other shapes: a random scatter and the
// brand wordmark. Morphing is one spring per point, started after its own
// small delay. Points are drawn with Canvas.drawRawPoints, sorted every frame
// into a few brightness buckets: one draw call, size and opacity per bucket.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'lcd.dart';
import 'math3d.dart';
import 'mesh.dart';

class PointCloud {
  PointCloud(
    this.model, {
    this.count = 15000,
    int seed = 7,
    required String wordmark,
    double wordmarkWidth = 150,
  }) : _base = Float32List(count * 3),
       _normal = Float32List(count * 3),
       _lift = Float32List(count),
       _glow = Float32List(count),
       _lit = Float32List(count),
       jitter = Float32List(count),
       accent = Uint8List(count),
       part = Uint8List(count),
       scatter = Float32List(count * 3),
       wordmark = Float32List(count * 3),
       product = Float32List(count * 3),
       position = Float32List(count * 3),
       velocity = Float32List(count * 3) {
    final rng = math.Random(seed);
    _sampleSurface(rng);
    _sampleWordmark(wordmark, wordmarkWidth, rng);
    for (var i = 0; i < count; i++) {
      jitter[i] = rng.nextDouble();
      _glow[i] = 0.35 + 0.65 * rng.nextDouble();
      // A wide, deep volume: some points start behind the eye plane's edge
      // and sweep past it on the way in.
      scatter[i * 3] = (rng.nextDouble() - 0.5) * 1100;
      scatter[i * 3 + 1] = (rng.nextDouble() - 0.5) * 1500;
      scatter[i * 3 + 2] = -700 + rng.nextDouble() * 960;
    }
    for (var b = 0; b < bucketCount; b++) {
      final data = Float32List(count * 2);
      _buckets.add(data);
      // A "ladder" of views of growing length over the same memory. A frame
      // picks the shortest one that fits, so drawing a partly filled bucket
      // needs no new object.
      _ladders.add([
        for (var len = _rung; len < count * 2 + _rung; len += _rung)
          Float32List.sublistView(data, 0, math.min(len, count * 2)),
      ]);
      final isAccent = b == bucketCount - 1;
      final shade = isAccent ? 1.0 : (b + 1) / (bucketCount - 1);
      _paints.add(
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = isAccent ? 2.2 : 1.0 + 1.4 * shade,
      );
      _widths.add(isAccent ? 2.2 : 1.0 + 1.4 * shade);
      final alpha = isAccent ? 0.95 : 0.10 + 0.90 * shade * shade;
      _colors.add([
        for (var level = 0; level <= _levels; level++)
          Color.fromARGB(
            (255 * alpha * level / _levels).round(),
            isAccent ? 0xFF : 0xEF,
            isAccent ? 0xB0 : 0xEA,
            isAccent ? 0x00 : 0xE0,
          ),
      ]);
    }
  }

  final Model model;
  final int count;

  /// Brightness buckets, plus one for points on amber parts.
  static const int bucketCount = 7;
  static const int _rung = 512; // floats: 256 points
  static const int _levels = 32;

  // Per point, fixed at startup.
  final Float32List _base; // position on the model
  final Float32List _normal;
  final Float32List _lift; // how far its part travels when exploded
  final Float32List _glow; // brightness when not lit by its surface

  /// A random number per point in 0..1 (morph delay, burst strength).
  final Float32List jitter;

  /// 1 for points that sit on an amber part.
  final Uint8List accent;

  /// Index into `model.parts` of the part each point sits on.
  final Uint8List part;

  /// The three shapes, as xyz in view space (x right, y up, z to the eye).
  /// [product] depends on the pose: refresh it with [poseProduct].
  final Float32List scatter, wordmark, product;

  /// Where the points are now, and how fast they are moving.
  final Float32List position, velocity;

  final Float32List _lit; // surface lighting under the current pose
  final Projector _pose = Projector();

  final List<Float32List> _buckets = [];
  final List<List<Float32List>> _ladders = [];
  final List<Paint> _paints = [];
  final List<double> _widths = [];
  final List<List<Color>> _colors = [];
  final Int32List _fill = Int32List(bucketCount);

  /// Points submitted by the last [project] (those in front of the eye).
  int drawn = 0;

  // The same key light as the solid renderer, so the cloud and the mesh
  // agree about which side is lit.
  static const double _keyX = -0.448, _keyY = 0.647, _keyZ = 0.617;

  void _sampleSurface(math.Random rng) {
    // Running total of (area x density) over every triangle of every part.
    final parts = model.parts;
    final cumulative = Float64List(model.triangleCount);
    final owner = Uint8List(model.triangleCount);
    final pos = model.positions, idx = model.indices;
    var total = 0.0, t = 0;
    for (var pi = 0; pi < parts.length; pi++) {
      final p = parts[pi];
      for (var k = p.iStart; k < p.iStart + p.iCount; k += 3, t++) {
        final a = idx[k] * 3, b = idx[k + 1] * 3, c = idx[k + 2] * 3;
        final ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1];
        final uz = pos[b + 2] - pos[a + 2];
        final vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1];
        final vz = pos[c + 2] - pos[a + 2];
        final cx = uy * vz - uz * vy, cy = uz * vx - ux * vz;
        final cz = ux * vy - uy * vx;
        total += 0.5 * math.sqrt(cx * cx + cy * cy + cz * cz) * p.density;
        cumulative[t] = total;
        owner[t] = pi;
      }
    }
    final nor = model.normals;
    for (var i = 0; i < count; i++) {
      final pick = rng.nextDouble() * total;
      var lo = 0, hi = cumulative.length - 1;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (cumulative[mid] < pick) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      // A uniformly random point inside the triangle.
      var u = rng.nextDouble(), v = rng.nextDouble();
      if (u + v > 1) {
        u = 1 - u;
        v = 1 - v;
      }
      final w = 1 - u - v;
      final a = idx[lo * 3] * 3, b = idx[lo * 3 + 1] * 3;
      final c = idx[lo * 3 + 2] * 3;
      var nx = 0.0, ny = 0.0, nz = 0.0;
      for (var axis = 0; axis < 3; axis++) {
        _base[i * 3 + axis] =
            pos[a + axis] * w + pos[b + axis] * u + pos[c + axis] * v;
      }
      nx = nor[a] * w + nor[b] * u + nor[c] * v;
      ny = nor[a + 1] * w + nor[b + 1] * u + nor[c + 1] * v;
      nz = nor[a + 2] * w + nor[b + 2] * u + nor[c + 2] * v;
      final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
      _normal[i * 3] = nx / nl;
      _normal[i * 3 + 1] = ny / nl;
      _normal[i * 3 + 2] = nz / nl;
      final p = parts[owner[lo]];
      part[i] = owner[lo];
      _lift[i] = p.explode;
      // Amber parts: strong red, hardly any blue.
      accent[i] = p.r > 0.9 && p.b < 0.2 && p.surface != Surface.glass ? 1 : 0;
    }
  }

  void _sampleWordmark(String text, double width, math.Random rng) {
    // Every lit segment of every letter, as triangles, with running area.
    final tris = <double>[];
    final cumulative = <double>[];
    var pen = 0.0, total = 0.0;
    for (var n = 0; n < text.length; n++) {
      final code = text.codeUnitAt(n);
      final mask = Lcd.maskOf(code);
      for (var bit = 0; bit < Lcd.shapeCount; bit++) {
        if (mask & (1 << bit) == 0) continue;
        final poly = Lcd.polygons[bit];
        for (var k = 2; k + 3 < poly.length; k += 2) {
          final ax = poly[0] + pen, ay = poly[1];
          final bx = poly[k] + pen, by = poly[k + 1];
          final cx = poly[k + 2] + pen, cy = poly[k + 3];
          tris.addAll([ax, ay, bx, by, cx, cy]);
          total += ((bx - ax) * (cy - ay) - (cx - ax) * (by - ay)).abs() / 2;
          cumulative.add(total);
        }
      }
      pen += Lcd.advanceOf(code);
    }
    final lineWidth = pen - (Lcd.advance - Lcd.cellWidth - Lcd.slant);
    final scale = width / lineWidth;
    for (var i = 0; i < count; i++) {
      final pick = rng.nextDouble() * total;
      var t = 0;
      while (cumulative[t] < pick && t < cumulative.length - 1) {
        t++;
      }
      var u = rng.nextDouble(), v = rng.nextDouble();
      if (u + v > 1) {
        u = 1 - u;
        v = 1 - v;
      }
      final w = 1 - u - v, k = t * 6;
      final x = tris[k] * w + tris[k + 2] * u + tris[k + 4] * v;
      final y = tris[k + 1] * w + tris[k + 3] * u + tris[k + 5] * v;
      wordmark[i * 3] = (x - lineWidth / 2) * scale;
      wordmark[i * 3 + 1] = (0.5 - y) * scale;
      wordmark[i * 3 + 2] = (rng.nextDouble() - 0.5) * 6;
    }
  }

  /// Recomputes [product] and its lighting for a pose of the model, using
  /// the same rotation, explode and pivot as the solid renderer.
  void poseProduct({
    required double yaw,
    required double pitch,
    double explode = 0,
    double pivotZ = 0,
  }) {
    final pr = _pose..setPose(yaw, pitch);
    final m00 = pr.m00, m01 = pr.m01, m02 = pr.m02;
    final m10 = pr.m10, m11 = pr.m11, m12 = pr.m12;
    final m20 = pr.m20, m21 = pr.m21, m22 = pr.m22;
    final base = _base, normal = _normal, out = product, lit = _lit;
    for (var i = 0; i < count; i++) {
      final k = i * 3;
      final x = base[k], y = base[k + 1];
      final z = base[k + 2] + _lift[i] * explode - pivotZ;
      out[k] = m00 * x + m01 * y + m02 * z;
      out[k + 1] = m10 * x + m11 * y + m12 * z;
      out[k + 2] = m20 * x + m21 * y + m22 * z;
      final ox = normal[k], oy = normal[k + 1], oz = normal[k + 2];
      final nx = m00 * ox + m01 * oy + m02 * oz;
      final ny = m10 * ox + m11 * oy + m12 * oz;
      final nz = m20 * ox + m21 * oy + m22 * oz;
      // Surfaces facing away stay faintly visible: this is an X-ray.
      if (nz < 0) {
        lit[i] = 0.12;
      } else {
        var ndl = nx * _keyX + ny * _keyY + nz * _keyZ;
        if (ndl < 0) ndl = 0;
        lit[i] = 0.30 + 0.70 * ndl;
      }
    }
  }

  /// Puts every point exactly on [shape] and stops it.
  void snap(Float32List shape) {
    position.setAll(0, shape);
    velocity.fillRange(0, velocity.length, 0);
  }

  /// Advances the springs by [dt] seconds. Each point is pulled toward its
  /// place in [from] until [time] passes its own delay (up to [delaySpan]
  /// seconds), then toward its place in [to].
  void step(
    double dt,
    Float32List from,
    Float32List to,
    double time, {
    double delaySpan = 0.3,
    double stiffness = 90,
    double damping = 14,
  }) {
    final p = position, v = velocity, jit = jitter;
    for (var i = 0; i < count; i++) {
      final target = time >= jit[i] * delaySpan ? to : from;
      final k = i * 3;
      final vx = v[k] + (stiffness * (target[k] - p[k]) - damping * v[k]) * dt;
      final vy =
          v[k + 1] +
          (stiffness * (target[k + 1] - p[k + 1]) - damping * v[k + 1]) * dt;
      final vz =
          v[k + 2] +
          (stiffness * (target[k + 2] - p[k + 2]) - damping * v[k + 2]) * dt;
      v[k] = vx;
      v[k + 1] = vy;
      v[k + 2] = vz;
      p[k] += vx * dt;
      p[k + 1] += vy * dt;
      p[k + 2] += vz * dt;
    }
  }

  /// Throws every point outward from the centre: the burst between shapes.
  void kick(double speed) {
    final p = position, v = velocity;
    for (var i = 0; i < count; i++) {
      final k = i * 3;
      final x = p[k], y = p[k + 1];
      final len = math.sqrt(x * x + y * y) + 1;
      final s = speed * (0.35 + jitter[i]);
      v[k] += x / len * s;
      v[k + 1] += y / len * s;
      v[k + 2] += (_glow[i] - 0.6) * s * 1.6;
    }
  }

  /// Projects the points to the screen and sorts them into buckets.
  ///
  /// [lightMix] blends each point's brightness from its own fixed glow (0)
  /// to the lighting of the surface it sits on (1). By default the springs'
  /// [position] is drawn; pass [shape] (for instance [product]) to draw a
  /// shape rigidly instead. Allocates nothing.
  void project({
    required double cx,
    required double cy,
    required double scale,
    double distance = 460,
    double lightMix = 1,
    Float32List? shape,
  }) {
    final fill = _fill..fillRange(0, bucketCount, 0);
    final p = shape ?? position, glow = _glow, lit = _lit, buckets = _buckets;
    const levels = bucketCount - 1;
    for (var i = 0; i < count; i++) {
      final k = i * 3;
      final z = p[k + 2];
      if (z > distance - 40) continue; // at or behind the eye
      final w = distance / (distance - z);
      int b;
      if (accent[i] != 0 && lightMix > 0.5) {
        b = levels;
      } else {
        // Nearer points are a little brighter.
        var depth = 1 + z * 0.0022;
        if (depth < 0.45) depth = 0.45;
        if (depth > 1.2) depth = 1.2;
        final shade = (glow[i] + (lit[i] - glow[i]) * lightMix) * depth;
        b = (shade * levels).toInt();
        if (b < 0) b = 0;
        if (b > levels - 1) b = levels - 1;
      }
      final data = buckets[b];
      final n = fill[b];
      data[n] = cx + p[k] * w * scale;
      data[n + 1] = cy - p[k + 1] * w * scale;
      fill[b] = n + 2;
    }
    drawn = 0;
    for (var b = 0; b < bucketCount; b++) {
      drawn += fill[b] >> 1;
    }
  }

  /// Draws what the last [project] produced. Allocates nothing.
  void draw(Canvas canvas, {double opacity = 1, double size = 1}) {
    var level = (opacity * _levels).round();
    if (level <= 0) return;
    if (level > _levels) level = _levels;
    for (var b = 0; b < bucketCount; b++) {
      final used = _fill[b];
      if (used == 0) continue;
      final view = _ladders[b][(used - 1) ~/ _rung];
      // Park the unused tail of this view far off screen.
      for (var n = used; n < view.length; n++) {
        view[n] = -1e5;
      }
      canvas.drawRawPoints(
        PointMode.points,
        view,
        _paints[b]
          ..color = _colors[b][level]
          ..strokeWidth = _widths[b] * size,
      );
    }
  }
}
