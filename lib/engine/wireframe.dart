// The model as lines: every edge of every triangle, drawn from the screen
// positions the solid renderer has just computed. Nothing is transformed
// twice.
//
// Edges are found once, at startup, with the two triangles on either side
// of each. A frame then keeps an edge if either of its triangles faces the
// eye (or every edge, when culling is off). Each kept edge becomes a thin
// quad of two triangles, written into buffers that never change size, and
// all of them go to the GPU in one Canvas.drawVertices call: geometry the
// GPU can draw as it is, rather than fifteen thousand lines for the engine
// to turn into geometry every frame. Like the point cloud, a frame uses the
// shortest of a few pre-made views of the buffers and parks the unused tail
// off screen, so nothing is allocated per frame but the Vertices object.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'mesh.dart';
import 'renderer.dart';

class Wireframe {
  Wireframe(this.model) {
    final parts = model.parts;
    final a = <int>[], b = <int>[], t0 = <int>[], t1 = <int>[], kind = <int>[];
    _partEdges = Int32List(parts.length + 1);
    for (var pi = 0; pi < parts.length; pi++) {
      _partEdges[pi] = a.length;
      final part = parts[pi];
      final seen = <int, int>{};
      final idx = model.indices;
      // Paper edges, amber edges for the amber details, and faint glass.
      final kindOf = part.surface == Surface.glass
          ? 2
          : (part.r > 0.9 && part.b < 0.2 ? 1 : 0);
      for (var t = part.iStart; t < part.iStart + part.iCount; t += 3) {
        final tri = t ~/ 3;
        for (var e = 0; e < 3; e++) {
          // Vertices on a seam are split (one per normal); weld them by
          // position so the seam is one edge, not two.
          final u = _weld(idx[t + e]), v = _weld(idx[t + (e + 1) % 3]);
          final key = u < v ? u * 65536 + v : v * 65536 + u;
          final found = seen[key];
          if (found == null) {
            seen[key] = a.length;
            a.add(idx[t + e]);
            b.add(idx[t + (e + 1) % 3]);
            t0.add(tri);
            t1.add(-1);
            kind.add(kindOf);
          } else if (t1[found] < 0) {
            t1[found] = tri;
          }
        }
      }
    }
    _partEdges[parts.length] = a.length;
    _a = Uint16List.fromList(a);
    _b = Uint16List.fromList(b);
    _t0 = Int32List.fromList(t0);
    _t1 = Int32List.fromList(t1);
    _amber = Uint8List.fromList(kind);
    _front = Uint8List(model.triangleCount);
    final corners = a.length * 6 + _quadRung;
    _quadXY = Float32List(corners * 2);
    _quadRgba = Int32List(corners);
    for (var len = _quadRung; len < corners + _quadRung; len += _quadRung) {
      final n = math.min(len, corners);
      _quadViews.add((
        Float32List.sublistView(_quadXY, 0, n * 2),
        Int32List.sublistView(_quadRgba, 0, n),
      ));
    }
    for (var k = 0; k < 3; k++) {
      final data = Float32List(a.length * 4 + _rung);
      _lines.add(data);
      _ladders.add([
        for (var len = _rung; len < data.length + _rung; len += _rung)
          Float32List.sublistView(data, 0, math.min(len, data.length)),
      ]);
    }
  }

  final Model model;

  /// Edges, as vertex pairs, with the triangles on either side (-1 = none).
  late final Uint16List _a, _b;
  late final Int32List _t0, _t1;

  /// Which paint an edge uses: 0 paper, 1 amber (amber parts), 2 glass.
  late final Uint8List _amber;

  /// First edge of each part (and one past the last).
  late final Int32List _partEdges;

  late final Uint8List _front;

  /// Line ends for the paper [0], amber [1] and glass [2] edges.
  final List<Float32List> _lines = [];
  final List<List<Float32List>> _ladders = [];
  final Int32List _used = Int32List(3);
  static const int _rung = 4096;

  /// The quads: six corners (two triangles) per edge, and their colours.
  late final Float32List _quadXY;
  late final Int32List _quadRgba;
  final List<(Float32List, Int32List)> _quadViews = [];
  static const int _quadRung = 6 * 512;
  int _quadUsed = 0;
  final Paint _quadPaint = Paint();

  /// How many edges the last [update] kept.
  int edges = 0;

  /// Total number of distinct edges in the model.
  int get edgeCount => _a.length;

  final Map<String, int> _welds = {};
  final Map<int, int> _weldOf = {};

  int _weld(int v) {
    final known = _weldOf[v];
    if (known != null) return known;
    final p = model.positions;
    final key =
        '${(p[v * 3] * 100).round()},${(p[v * 3 + 1] * 100).round()},'
        '${(p[v * 3 + 2] * 100).round()}';
    return _weldOf[v] = _welds.putIfAbsent(key, () => v);
  }

  /// Collects the edges to draw from what [renderer] computed in its last
  /// update. With [cull], edges between two triangles facing away are left
  /// out (what the solid renderer drops); without it, every edge is kept.
  /// With [backOnly], only those left-out edges are kept: drawn with the
  /// culled set, each edge is drawn exactly once. Parts the renderer is not
  /// showing are skipped. Allocates nothing.
  void update(
    SceneRenderer renderer, {
    bool cull = true,
    bool backOnly = false,
  }) {
    if (backOnly) cull = true;
    final screen = renderer.screenPositions;
    final idx = model.indices, front = _front, parts = model.parts;
    final visible = renderer.visible;
    final used = _used..fillRange(0, 3, 0);
    edges = 0;
    for (var pi = 0; pi < parts.length; pi++) {
      if (visible[pi] == 0) continue;
      final part = parts[pi];
      if (cull) {
        for (var t = part.iStart; t < part.iStart + part.iCount; t += 3) {
          final a = idx[t], b = idx[t + 1], c = idx[t + 2];
          final ax = screen[a * 2], ay = screen[a * 2 + 1];
          front[t ~/ 3] =
              (screen[b * 2] - ax) * (screen[c * 2 + 1] - ay) -
                      (screen[c * 2] - ax) * (screen[b * 2 + 1] - ay) <
                  0
              ? 1
              : 0;
        }
      }
      for (var e = _partEdges[pi]; e < _partEdges[pi + 1]; e++) {
        if (cull) {
          final t1 = _t1[e];
          final hidden = front[_t0[e]] == 0 && (t1 < 0 || front[t1] == 0);
          if (hidden != backOnly) continue;
        }
        final k = _amber[e];
        final data = _lines[k];
        var o = used[k];
        final a = _a[e], b = _b[e];
        data[o++] = screen[a * 2];
        data[o++] = screen[a * 2 + 1];
        data[o++] = screen[b * 2];
        data[o++] = screen[b * 2 + 1];
        used[k] = o;
        edges++;
      }
    }
  }

  /// Draws the edges kept by the last [update] in the colour and width of
  /// [paper] for most of them, [amber] for the amber parts and [glass] (or
  /// [paper]) for the glass. Allocates nothing but the Vertices object.
  void draw(Canvas canvas, Paint paper, Paint amber, [Paint? glass]) {
    final xy = _quadXY, rgba = _quadRgba;
    var c = 0;
    for (var k = 0; k < 3; k++) {
      final used = _used[k];
      if (used == 0) continue;
      final paint = k == 0 ? paper : (k == 1 ? amber : glass ?? paper);
      final colour = paint.color.toARGB32();
      if (colour >>> 24 == 0) continue;
      final half = paint.strokeWidth / 2;
      final ends = _lines[k];
      for (var i = 0; i < used; i += 4) {
        final x0 = ends[i],
            y0 = ends[i + 1],
            x1 = ends[i + 2],
            y1 = ends[i + 3];
        final dx = x1 - x0, dy = y1 - y0;
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 1e-6) continue;
        final nx = -dy / len * half, ny = dx / len * half;
        final o = c * 2;
        // Two triangles: (a, b, c) and (a, c, d) around the line.
        xy[o] = x0 + nx;
        xy[o + 1] = y0 + ny;
        xy[o + 2] = x0 - nx;
        xy[o + 3] = y0 - ny;
        xy[o + 4] = x1 - nx;
        xy[o + 5] = y1 - ny;
        xy[o + 6] = x0 + nx;
        xy[o + 7] = y0 + ny;
        xy[o + 8] = x1 - nx;
        xy[o + 9] = y1 - ny;
        xy[o + 10] = x1 + nx;
        xy[o + 11] = y1 + ny;
        for (var j = 0; j < 6; j++) {
          rgba[c + j] = colour;
        }
        c += 6;
      }
    }
    // Corners left over from a busier frame are parked off screen.
    for (var i = c; i < _quadUsed; i++) {
      xy[i * 2] = -1e5;
      xy[i * 2 + 1] = -1e5;
      rgba[i] = 0;
    }
    _quadUsed = c;
    if (c == 0) return;
    final (positions, colours) = _quadViews[(c - 1) ~/ _quadRung];
    final vertices = Vertices.raw(
      VertexMode.triangles,
      positions,
      colors: colours,
    );
    // BlendMode.dst = take the vertex colours and ignore the paint colour.
    canvas.drawVertices(vertices, BlendMode.dst, _quadPaint);
    vertices.dispose();
  }

  /// Draws every vertex the renderer projected (of the parts it shows) as
  /// a dot, for the first stage of the how-it's-made screen.
  void drawVertices(Canvas canvas, SceneRenderer renderer, Paint paint) {
    final screen = renderer.screenPositions, parts = model.parts;
    final data = _lines[0];
    var o = 0;
    for (var pi = 0; pi < parts.length; pi++) {
      if (renderer.visible[pi] == 0) continue;
      final p = parts[pi];
      final end = (p.vStart + p.vCount) * 2;
      for (var i = p.vStart * 2; i < end && o < data.length; i++) {
        data[o++] = screen[i];
      }
    }
    _used[0] = 0; // the line buffer now holds dots: lines must be rebuilt
    if (o == 0) return;
    final view = _ladders[0][(o - 1) ~/ _rung];
    for (var n = o; n < view.length; n++) {
      view[n] = -1e5;
    }
    canvas.drawRawPoints(PointMode.points, view, paint);
  }
}
