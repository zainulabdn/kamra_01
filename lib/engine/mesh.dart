// Mesh data for the software 3D pipeline.
//
// A Mesh is three flat typed lists (positions, normals, triangle indices).
// A Part is a mesh plus how to shade it, how far it travels when the model
// explodes, and where it sits in the draw order. A Model concatenates every
// part into one set of buffers so the renderer can submit the whole scene in
// a single drawVertices call.

import 'dart:math' as math;
import 'dart:typed_data';

class Mesh {
  Mesh(this.positions, this.normals, this.indices, [Float32List? aux])
    : aux = aux ?? Float32List(positions.length ~/ 3);

  /// xyz per vertex.
  final Float32List positions;

  /// Unit normal per vertex.
  final Float32List normals;

  /// Three vertex indices per triangle, counter-clockwise seen from outside.
  final Uint16List indices;

  /// One spare 0..1 value per vertex (glass uses it for "distance to rim").
  final Float32List aux;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;

  Mesh translated(double dx, double dy, double dz) {
    final p = Float32List.fromList(positions);
    for (var i = 0; i < p.length; i += 3) {
      p[i] += dx;
      p[i + 1] += dy;
      p[i + 2] += dz;
    }
    return Mesh(p, normals, indices, aux);
  }

  /// Rotates the mesh so its +Z axis points along +Y (for top-plate dials).
  Mesh zToY() {
    final p = Float32List(positions.length);
    final n = Float32List(normals.length);
    for (var i = 0; i < p.length; i += 3) {
      p[i] = positions[i];
      p[i + 1] = positions[i + 2];
      p[i + 2] = -positions[i + 1];
      n[i] = normals[i];
      n[i + 1] = normals[i + 2];
      n[i + 2] = -normals[i + 1];
    }
    return Mesh(p, n, indices, aux);
  }

  /// Rotates the mesh so its +Y axis points along +Z (for plates that sit
  /// flat against the front or back of the body).
  Mesh yToZ() {
    final p = Float32List(positions.length);
    final n = Float32List(normals.length);
    for (var i = 0; i < p.length; i += 3) {
      p[i] = positions[i];
      p[i + 1] = -positions[i + 2];
      p[i + 2] = positions[i + 1];
      n[i] = normals[i];
      n[i + 1] = -normals[i + 2];
      n[i + 2] = normals[i + 1];
    }
    return Mesh(p, n, indices, aux);
  }

  /// Turns the mesh half a turn about Y so its +Z side faces -Z.
  Mesh facingBack() {
    final p = Float32List.fromList(positions);
    final n = Float32List.fromList(normals);
    for (var i = 0; i < p.length; i += 3) {
      p[i] = -p[i];
      p[i + 2] = -p[i + 2];
      n[i] = -n[i];
      n[i + 2] = -n[i + 2];
    }
    return Mesh(p, n, indices, aux);
  }

  /// The same surface seen from the other side.
  Mesh flipped() {
    final n = Float32List(normals.length);
    for (var i = 0; i < n.length; i++) {
      n[i] = -normals[i];
    }
    final idx = Uint16List(indices.length);
    for (var i = 0; i < idx.length; i += 3) {
      idx[i] = indices[i];
      idx[i + 1] = indices[i + 2];
      idx[i + 2] = indices[i + 1];
    }
    return Mesh(positions, n, idx, aux);
  }

  /// Concatenates meshes. Triangles keep their order, which is the order they
  /// are drawn in, so put hidden-first surfaces first.
  static Mesh merge(List<Mesh> meshes) {
    var v = 0, t = 0;
    for (final m in meshes) {
      v += m.vertexCount;
      t += m.indices.length;
    }
    final p = Float32List(v * 3), n = Float32List(v * 3), a = Float32List(v);
    final idx = Uint16List(t);
    var vo = 0, io = 0;
    for (final m in meshes) {
      p.setAll(vo * 3, m.positions);
      n.setAll(vo * 3, m.normals);
      a.setAll(vo, m.aux);
      for (var i = 0; i < m.indices.length; i++) {
        idx[io + i] = m.indices[i] + vo;
      }
      vo += m.vertexCount;
      io += m.indices.length;
    }
    return Mesh(p, n, idx, a);
  }
}

/// Collects vertices and triangles at build time (never used per frame).
class MeshBuilder {
  final List<double> _p = [];
  final List<double> _n = [];
  final List<double> _a = [];
  final List<int> _i = [];

  int get vertexCount => _a.length;

  int vertex(
    double x,
    double y,
    double z,
    double nx,
    double ny,
    double nz, [
    double aux = 0,
  ]) {
    _p
      ..add(x)
      ..add(y)
      ..add(z);
    _n
      ..add(nx)
      ..add(ny)
      ..add(nz);
    _a.add(aux);
    return _a.length - 1;
  }

  /// Adds a triangle, dropping it if it has no area and winding it so that it
  /// is counter-clockwise when seen from the side its normals point to.
  void tri(int a, int b, int c) {
    final ax = _p[a * 3], ay = _p[a * 3 + 1], az = _p[a * 3 + 2];
    final ux = _p[b * 3] - ax, uy = _p[b * 3 + 1] - ay, uz = _p[b * 3 + 2] - az;
    final vx = _p[c * 3] - ax, vy = _p[c * 3 + 1] - ay, vz = _p[c * 3 + 2] - az;
    final gx = uy * vz - uz * vy,
        gy = uz * vx - ux * vz,
        gz = ux * vy - uy * vx;
    if (gx * gx + gy * gy + gz * gz < 1e-10) return;
    final d =
        gx * (_n[a * 3] + _n[b * 3] + _n[c * 3]) +
        gy * (_n[a * 3 + 1] + _n[b * 3 + 1] + _n[c * 3 + 1]) +
        gz * (_n[a * 3 + 2] + _n[b * 3 + 2] + _n[c * 3 + 2]);
    if (d >= 0) {
      _i
        ..add(a)
        ..add(b)
        ..add(c);
    } else {
      _i
        ..add(a)
        ..add(c)
        ..add(b);
    }
  }

  void quad(int a, int b, int c, int d) {
    tri(a, b, c);
    tri(a, c, d);
  }

  Mesh build() => Mesh(
    Float32List.fromList(_p),
    Float32List.fromList(_n),
    Uint16List.fromList(_i),
    Float32List.fromList(_a),
  );
}

/// How a part reacts to light.
enum Surface { matte, satin, glass }

/// Which side of the body a part is attached to. Zones are separated from the
/// body by a plane, which makes their draw order exact (see camera_model).
enum Zone { base, front, back, top }

/// Role of a part that sits on the lens axis.
enum Role {
  /// Not on the lens axis.
  solid,

  /// Inside wall of a ring: drawn before whatever the ring contains.
  inner,

  /// Glass, iris, sensor: lives inside rings until the lens explodes.
  content,

  /// Outside of a ring: drawn after whatever the ring contains.
  hull,
}

class Part {
  Part(
    this.name,
    this.mesh, {
    required int color,
    this.surface = Surface.matte,
    this.explode = 0,
    this.zone = Zone.base,
    this.role = Role.solid,
    this.slabMin = 0,
    this.slabMax = 0,
    this.stack = 0,
    this.stackPlane = 0,
    this.density = 1,
    double? anchorZ,
    this.sortTriangles = false,
    this.detachable = false,
  }) : r = ((color >> 16) & 0xFF) / 255,
       g = ((color >> 8) & 0xFF) / 255,
       b = (color & 0xFF) / 255 {
    var lo = double.infinity, hi = -double.infinity;
    var sx = 0.0, sy = 0.0;
    final p = mesh.positions;
    for (var i = 0; i < p.length; i += 3) {
      sx += p[i];
      sy += p[i + 1];
      lo = math.min(lo, p[i + 2]);
      hi = math.max(hi, p[i + 2]);
    }
    minZ = lo;
    maxZ = hi;
    this.anchorZ = anchorZ ?? (lo + hi) / 2;
    centerX = sx / mesh.vertexCount;
    centerY = sy / mesh.vertexCount;
  }

  final String name;
  final Mesh mesh;
  final double r, g, b;
  final Surface surface;

  /// Travel along the lens axis (+Z), in model units, at explode = 1.
  final double explode;

  final Zone zone;
  final Role role;

  /// X extent of the group this part belongs to (front, back and top zones).
  final double slabMin, slabMax;

  /// Order inside a group of parts stacked outward from the body, 0 being
  /// the one touching it. [stackPlane] is where the two meet, measured
  /// along the zone's outward axis. Seen from beyond that plane the higher
  /// part is nearer and draws later; seen from the other side it is the
  /// reverse.
  final int stack;
  final double stackPlane;

  /// How densely the point cloud covers this part, relative to the body.
  final double density;

  /// Depth-sort this part's triangles every frame (non-convex parts only).
  final bool sortTriangles;

  /// Part of the removable lens: it travels with `lensShift` and turns with
  /// `lensTwist` when a lens is swapped (see SceneRenderer).
  final bool detachable;

  /// Extent along the lens axis at rest.
  late final double minZ, maxZ;

  /// The plane that decides whether a piece of glass counts as inside a
  /// ring or outside it: the middle of its rim (its widest, thinnest part),
  /// not the middle of its bulging faces.
  late final double anchorZ;
  late final double centerX, centerY;

  // Ranges inside the owning Model's shared buffers.
  int vStart = 0, vCount = 0, iStart = 0, iCount = 0;
}

/// Writes two sort keys per part; parts are drawn in ascending (k1, k2).
/// [shift] is how far the detachable parts (the lens) have travelled along
/// the lens axis, on top of [explode].
typedef PartKeyer = void Function(
  Model model,
  double eyeX,
  double eyeY,
  double eyeZ,
  double explode,
  double shift,
  Float64List k1,
  Float64List k2,
);

class Model {
  Model(this.parts, {required this.keyer}) {
    var v = 0, i = 0;
    for (final p in parts) {
      p
        ..vStart = v
        ..vCount = p.mesh.vertexCount
        ..iStart = i
        ..iCount = p.mesh.indices.length;
      v += p.vCount;
      i += p.iCount;
    }
    assert(v <= 65536, 'Uint16 indices allow at most 65536 vertices');
    positions = Float32List(v * 3);
    normals = Float32List(v * 3);
    aux = Float32List(v);
    indices = Uint16List(i);
    for (final p in parts) {
      positions.setAll(p.vStart * 3, p.mesh.positions);
      normals.setAll(p.vStart * 3, p.mesh.normals);
      aux.setAll(p.vStart, p.mesh.aux);
      for (var k = 0; k < p.iCount; k++) {
        indices[p.iStart + k] = p.mesh.indices[k] + p.vStart;
      }
    }
  }

  final List<Part> parts;
  final PartKeyer keyer;

  late final Float32List positions, normals, aux;
  late final Uint16List indices;

  int get vertexCount => aux.length;
  int get triangleCount => indices.length ~/ 3;

  int indexOf(String name) => parts.indexWhere((p) => p.name == name);
}
