// The software 3D renderer.
//
// Each frame every vertex is rotated, projected to the screen and lit
// (key + fill light, a highlight and a rim light) into typed lists that are
// allocated once. Parts are put in back-to-front order, triangles facing
// away from the eye are dropped, and the whole scene goes to the GPU in one
// Canvas.drawVertices call. There is no depth buffer: order is everything.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'math3d.dart';
import 'mesh.dart';

class SceneRenderer {
  SceneRenderer(this.model)
    : visible = Uint8List(model.parts.length)
        ..fillRange(0, model.parts.length, 1),
      baseColor = Float32List(model.parts.length * 3),
      _screen = Float32List(model.vertexCount * 2),
      _viewZ = Float32List(model.vertexCount),
      _colors = Int32List(model.vertexCount),
      _indices = Uint16List(model.indices.length),
      _k1 = Float64List(model.parts.length),
      _k2 = Float64List(model.parts.length),
      _order = Int32List(model.parts.length),
      _rank = Int32List(model.parts.length) {
    var longest = 0;
    for (var i = 0; i < model.parts.length; i++) {
      _order[i] = i;
      final p = model.parts[i];
      baseColor
        ..[i * 3] = p.r
        ..[i * 3 + 1] = p.g
        ..[i * 3 + 2] = p.b;
      if (p.sortTriangles) {
        final count = p.iCount ~/ 3;
        final order = Int32List(count);
        for (var t = 0; t < count; t++) {
          order[t] = t;
        }
        _triOrder.add(order);
        longest = math.max(longest, count);
      } else {
        _triOrder.add(null);
      }
    }
    _triDepth = Float32List(longest);
  }

  final Model model;
  final Projector projector = Projector();

  /// 1 = draw this part, 0 = skip it. Indexed like `model.parts`.
  final Uint8List visible;

  /// Brightness of each part, 1 = as lit. Lower values push a part back so
  /// that others stand out. Indexed like `model.parts`.
  late final Float32List gain = Float32List(model.parts.length)
    ..fillRange(0, model.parts.length, 1);

  /// Colour of each part before lighting, as r, g, b from 0 to 1. It starts
  /// as the model's own colours; a finish changes it.
  final Float32List baseColor;

  /// 1 = lit as usual, 0 = every part flat in its base colour, with no
  /// light at all. Values between blend the two.
  double lighting = 1;

  /// 0 = usual colours, 1 = every part coloured by its place in the draw
  /// order, from blue (drawn first) through paper to amber (drawn last).
  double orderTint = 0;

  /// The detachable parts (the lens) slide this far out along the lens
  /// axis, in millimetres, and turn this far about it, in radians, which is
  /// how a lens is unscrewed and another screwed on. The axis passes
  /// through ([axisX], [axisY]).
  double lensShift = 0, lensTwist = 0;
  double axisX = 0, axisY = 0;

  /// Triangles submitted by the last [update] (after back-face culling).
  int visibleTriangles = 0;

  final Float32List _screen;
  final Float32List _viewZ;
  final Int32List _colors;
  final Uint16List _indices;
  final Float64List _k1, _k2;
  final Int32List _order, _rank;
  final List<Int32List?> _triOrder = [];
  late final Float32List _triDepth;
  final Paint _paint = Paint();
  int _indexCount = 0;

  // Unit light directions in view space: the lights stay put while the
  // model turns, like a product on a turntable in a studio.
  static const double _keyX = -0.448, _keyY = 0.647, _keyZ = 0.617;
  static const double _fillX = 0.793, _fillY = -0.226, _fillZ = 0.566;

  /// Screen positions (x, y per vertex) from the last [update].
  Float32List get screenPositions => _screen;

  /// Draw order of the parts from the last [update], as indices into
  /// `model.parts`.
  Int32List get partOrder => _order;

  /// View-space depth per vertex from the last [update] (larger = nearer).
  Float32List get viewDepths => _viewZ;

  /// Vertex colours (0xAARRGGBB) from the last [update], for tests.
  Int32List get debugColors => _colors;

  /// The triangles submitted by the last [update], in draw order. Only the
  /// first [submittedIndexCount] entries are meaningful.
  Uint16List get submittedIndices => _indices;
  int get submittedIndexCount => _indexCount;

  /// Sets the base colour of part [index] from a 0xAARRGGBB value.
  void setColor(int index, int argb) {
    baseColor
      ..[index * 3] = ((argb >> 16) & 0xFF) / 255
      ..[index * 3 + 1] = ((argb >> 8) & 0xFF) / 255
      ..[index * 3 + 2] = (argb & 0xFF) / 255;
  }

  /// Transforms, lights and orders the scene. Allocates nothing.
  ///
  /// [cx], [cy] is where the pivot (a point of the model, in millimetres)
  /// lands on screen and [scale] is pixels per millimetre at that depth.
  /// [roll] turns the picture about the line of sight; it does not change
  /// what is in front of what.
  void update({
    required double yaw,
    required double pitch,
    required double cx,
    required double cy,
    required double scale,
    double explode = 0,
    double pivotX = 0,
    double pivotY = 0,
    double pivotZ = 0,
    double distance = 460,
    double roll = 0,
  }) {
    final pr = projector
      ..cx = cx
      ..cy = cy
      ..scale = scale
      ..distance = distance
      ..setPose(yaw, pitch, roll);
    final parts = model.parts;
    final n = parts.length;

    // Order the parts first: the colours can depend on it. The order array
    // persists between frames, so this insertion sort usually finds
    // everything already in place.
    final k1 = _k1, k2 = _k2, order = _order;
    model.keyer(
      model,
      pr.eyeX + pivotX,
      pr.eyeY + pivotY,
      pr.eyeZ + pivotZ,
      explode,
      lensShift,
      k1,
      k2,
    );
    for (var i = 1; i < n; i++) {
      final p = order[i];
      final a = k1[p], b = k2[p];
      var j = i - 1;
      while (j >= 0) {
        final q = order[j];
        if (k1[q] < a || (k1[q] == a && k2[q] <= b)) break;
        order[j + 1] = q;
        j--;
      }
      order[j + 1] = p;
    }
    var shown = 0;
    for (var oi = 0; oi < n; oi++) {
      final pi = order[oi];
      if (visible[pi] != 0) _rank[pi] = shown++;
    }

    final m00 = pr.m00, m01 = pr.m01, m02 = pr.m02;
    final m10 = pr.m10, m11 = pr.m11, m12 = pr.m12;
    final m20 = pr.m20, m21 = pr.m21, m22 = pr.m22;
    final pos = model.positions, nor = model.normals, aux = model.aux;
    final screen = _screen, viewZ = _viewZ, colors = _colors;
    final light = lighting, tint = orderTint;
    final twistCos = math.cos(lensTwist), twistSin = math.sin(lensTwist);
    final twisting = lensTwist != 0;

    for (var pi = 0; pi < n; pi++) {
      if (visible[pi] == 0) continue;
      final part = parts[pi];
      final detached = part.detachable;
      final tz = part.explode * explode - pivotZ + (detached ? lensShift : 0);
      final twist = detached && twisting;
      var br = baseColor[pi * 3],
          bg = baseColor[pi * 3 + 1],
          bb = baseColor[pi * 3 + 2];
      if (tint > 0) {
        _orderColor(shown < 2 ? 0 : _rank[pi] / (shown - 1));
        br += (_tr - br) * tint;
        bg += (_tg - bg) * tint;
        bb += (_tb - bb) * tint;
      }
      final glass = part.surface == Surface.glass;
      final satin = part.surface == Surface.satin;
      final ambient = satin ? 0.26 : 0.34;
      final diffuse = satin ? 0.70 : 0.78;
      final gloss = satin ? 0.50 : 0.07;
      final rimGain = satin ? 0.24 : 0.34;
      final dim = gain[pi];
      final end = part.vStart + part.vCount;
      for (var v = part.vStart; v < end; v++) {
        final i3 = v * 3;
        var x = pos[i3] - pivotX, y = pos[i3 + 1] - pivotY;
        var ox = nor[i3], oy = nor[i3 + 1];
        if (twist) {
          // Turn about the lens axis, normals too.
          final ax = pos[i3] - axisX, ay = pos[i3 + 1] - axisY;
          x = axisX + ax * twistCos - ay * twistSin - pivotX;
          y = axisY + ax * twistSin + ay * twistCos - pivotY;
          final nx0 = ox;
          ox = nx0 * twistCos - oy * twistSin;
          oy = nx0 * twistSin + oy * twistCos;
        }
        final z = pos[i3 + 2] + tz;
        final vx = m00 * x + m01 * y + m02 * z;
        final vy = m10 * x + m11 * y + m12 * z;
        final vz = m20 * x + m21 * y + m22 * z;
        final w = distance / (distance - vz);
        screen[v * 2] = cx + vx * w * scale;
        screen[v * 2 + 1] = cy - vy * w * scale;
        viewZ[v] = vz;

        final oz = nor[i3 + 2];
        final nx = m00 * ox + m01 * oy + m02 * oz;
        final ny = m10 * ox + m11 * oy + m12 * oz;
        final nz = m20 * ox + m21 * oy + m22 * oz;

        // Unit vector from the vertex to the eye.
        var ex = -vx, ey = -vy, ez = distance - vz;
        final el = 1 / math.sqrt(ex * ex + ey * ey + ez * ez);
        ex *= el;
        ey *= el;
        ez *= el;
        final ndv = nx * ex + ny * ey + nz * ez;
        var ndl = nx * _keyX + ny * _keyY + nz * _keyZ;
        if (ndl < 0) ndl = 0;
        var ndf = nx * _fillX + ny * _fillY + nz * _fillZ;
        if (ndf < 0) ndf = 0;
        // Highlight: how well the normal lines up with the half vector.
        final hx = _keyX + ex, hy = _keyY + ey, hz = _keyZ + ez;
        var ndh =
            (nx * hx + ny * hy + nz * hz) /
            math.sqrt(hx * hx + hy * hy + hz * hz);
        if (ndh < 0) ndh = 0;
        var spec = ndh * ndh;
        spec *= spec;
        spec *= spec; // ^8

        double r, g, b, a;
        if (glass) {
          spec *= spec;
          spec *= spec; // ^32
          spec *= light;
          final fresnel = 1 - (ndv < 0 ? -ndv : ndv);
          var edge = aux[v] * aux[v];
          edge *= edge; // amber only close to the rim
          final lit = 1 + (0.35 + 0.65 * ndl - 1) * light;
          // Almost clear and cool in the middle, amber and denser at the rim.
          r = (0.62 * (1 - edge) + br * edge) * lit + spec;
          g = (0.78 * (1 - edge) + bg * edge) * lit + spec;
          b = (0.95 * (1 - edge) + bb * edge) * lit + spec;
          a = 0.05 + 0.30 * fresnel * fresnel + 0.40 * edge + 0.8 * spec;
          if (a > 0.92) a = 0.92;
          a *= dim;
        } else {
          if (satin) {
            spec *= spec;
            spec *= spec; // ^32
          }
          final lin = 1 + (ambient + diffuse * (ndl + 0.3 * ndf) - 1) * light;
          final t = 1 - (ndv > 0 ? ndv : 0);
          final rim = rimGain * t * t * t * (0.55 + 0.45 * ny) * light;
          final hi = gloss * spec * light;
          r = (br * lin + hi + rim * 0.94) * dim;
          g = (bg * lin + hi + rim * 0.92) * dim;
          b = (bb * lin + hi + rim * 0.88) * dim;
          a = 1;
        }
        colors[v] =
            ((a * 255).toInt() << 24) |
            ((r >= 1 ? 255 : (r <= 0 ? 0 : (r * 255).toInt())) << 16) |
            ((g >= 1 ? 255 : (g <= 0 ? 0 : (g * 255).toInt())) << 8) |
            (b >= 1 ? 255 : (b <= 0 ? 0 : (b * 255).toInt()));
      }
    }

    // Emit the triangles that face the eye, part by part.
    final idx = model.indices, out = _indices;
    var o = 0;
    for (var oi = 0; oi < n; oi++) {
      final pi = order[oi];
      if (visible[pi] == 0) continue;
      final part = parts[pi];
      final tris = _triOrder[pi];
      if (tris == null) {
        final end = part.iStart + part.iCount;
        for (var t = part.iStart; t < end; t += 3) {
          final a = idx[t], b = idx[t + 1], c = idx[t + 2];
          final ax = screen[a * 2], ay = screen[a * 2 + 1];
          if ((screen[b * 2] - ax) * (screen[c * 2 + 1] - ay) -
                  (screen[c * 2] - ax) * (screen[b * 2 + 1] - ay) <
              0) {
            out[o] = a;
            out[o + 1] = b;
            out[o + 2] = c;
            o += 3;
          }
        }
      } else {
        // Non-convex part: sort its own triangles far to near first.
        final count = tris.length, depth = _triDepth, base = part.iStart;
        for (var t = 0; t < count; t++) {
          final k = base + t * 3;
          depth[t] = viewZ[idx[k]] + viewZ[idx[k + 1]] + viewZ[idx[k + 2]];
        }
        for (var i = 1; i < count; i++) {
          final p = tris[i];
          final dp = depth[p];
          var j = i - 1;
          while (j >= 0 && depth[tris[j]] > dp) {
            tris[j + 1] = tris[j];
            j--;
          }
          tris[j + 1] = p;
        }
        for (var i = 0; i < count; i++) {
          final t = base + tris[i] * 3;
          final a = idx[t], b = idx[t + 1], c = idx[t + 2];
          final ax = screen[a * 2], ay = screen[a * 2 + 1];
          if ((screen[b * 2] - ax) * (screen[c * 2 + 1] - ay) -
                  (screen[c * 2] - ax) * (screen[b * 2 + 1] - ay) <
              0) {
            out[o] = a;
            out[o + 1] = b;
            out[o + 2] = c;
            o += 3;
          }
        }
      }
    }
    // Slots left over from a busier frame become zero-area triangles, so the
    // index list never needs resizing.
    for (var i = o; i < _indexCount; i++) {
      out[i] = 0;
    }
    _indexCount = o;
    visibleTriangles = o ~/ 3;
  }

  double _tr = 0, _tg = 0, _tb = 0;

  /// Blue, paper, amber: the draw-order ramp, [t] from 0 (first) to 1.
  void _orderColor(double t) {
    const r0 = 0.12, g0 = 0.30, b0 = 0.62; // blue
    const r1 = 0.94, g1 = 0.92, b1 = 0.88; // paper
    const r2 = 1.00, g2 = 0.69, b2 = 0.00; // amber
    if (t < 0.5) {
      final u = t * 2;
      _tr = r0 + (r1 - r0) * u;
      _tg = g0 + (g1 - g0) * u;
      _tb = b0 + (b1 - b0) * u;
    } else {
      final u = t * 2 - 1;
      _tr = r1 + (r2 - r1) * u;
      _tg = g1 + (g2 - g1) * u;
      _tb = b1 + (b2 - b1) * u;
    }
  }

  /// Submits the last [update] to [canvas]. The Vertices object is the one
  /// unavoidable allocation per frame; it is released straight away.
  void draw(Canvas canvas) {
    final vertices = Vertices.raw(
      VertexMode.triangles,
      _screen,
      colors: _colors,
      indices: _indices,
    );
    // BlendMode.dst = take the vertex colours and ignore the paint colour.
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
  }
}
