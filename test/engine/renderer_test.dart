import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/mesh.dart';
import 'package:kamra_01/engine/renderer.dart';

void _noKeys(
  Model m,
  double ex,
  double ey,
  double ez,
  double explode,
  double shift,
  Float64List k1,
  Float64List k2,
) {}

void main() {
  test('back-face culling keeps triangles that face the eye', () {
    // One triangle in the z = 0 plane, counter-clockwise seen from +Z.
    final b = MeshBuilder();
    b.vertex(0, 0, 0, 0, 0, 1);
    b.vertex(10, 0, 0, 0, 0, 1);
    b.vertex(0, 10, 0, 0, 0, 1);
    b.tri(0, 1, 2);
    final model = Model([
      Part('tri', b.build(), color: 0xFFFFFFFF),
    ], keyer: _noKeys);
    final r = SceneRenderer(model);
    r.update(yaw: 0, pitch: 0, cx: 0, cy: 0, scale: 1);
    expect(r.visibleTriangles, 1);
    r.update(yaw: 60 * degrees, pitch: 0, cx: 0, cy: 0, scale: 1);
    expect(r.visibleTriangles, 1);
    r.update(yaw: 180 * degrees, pitch: 0, cx: 0, cy: 0, scale: 1);
    expect(r.visibleTriangles, 0);
    r.update(yaw: 120 * degrees, pitch: 0, cx: 0, cy: 0, scale: 1);
    expect(r.visibleTriangles, 0);
  });

  test('sortTriangles draws a non-convex part far to near', () {
    // Two parallel squares in one part, both facing +Z, at z = 0 and z = 5.
    // The nearer one is listed first, so only sorting gets the order right.
    final b = MeshBuilder();
    for (final z in [5.0, 0.0]) {
      final v = b.vertex(-5, -5, z, 0, 0, 1);
      b.vertex(5, -5, z, 0, 0, 1);
      b.vertex(5, 5, z, 0, 0, 1);
      b.vertex(-5, 5, z, 0, 0, 1);
      b.quad(v, v + 1, v + 2, v + 3);
    }
    List<int> order({required bool sort}) {
      final model = Model([
        Part('steps', b.build(), color: 0xFFFFFFFF, sortTriangles: sort),
      ], keyer: _noKeys);
      final r = SceneRenderer(model)
        ..update(yaw: 0.3, pitch: 0.1, cx: 0, cy: 0, scale: 1);
      expect(r.submittedIndexCount, 12);
      // First vertex of each submitted triangle, as "which square".
      return [for (var i = 0; i < 12; i += 3) r.submittedIndices[i] ~/ 4];
    }

    expect(order(sort: false), [0, 0, 1, 1], reason: 'as listed');
    expect(order(sort: true), [1, 1, 0, 0], reason: 'far square first');
  });

  group('KAMRA 01', () {
    final model = buildKamra01();
    final r = SceneRenderer(model);

    test('renders a sane frame from every direction', () {
      for (var yaw = 0; yaw < 360; yaw += 15) {
        for (final pitch in [-25.0, 0.0, 25.0]) {
          for (final explode in [0.0, 0.5, 1.0]) {
            r.update(
              yaw: yaw * degrees,
              pitch: pitch * degrees,
              explode: explode,
              cx: 200,
              cy: 400,
              scale: 2,
              pivotZ: lerpDouble(8, 92, explode),
              distance: lerpDouble(460, 760, explode),
            );
            // Roughly half of a closed model faces the eye.
            expect(r.visibleTriangles, greaterThan(model.triangleCount ~/ 5));
            expect(r.visibleTriangles, lessThan(model.triangleCount * 4 ~/ 5));
            for (final v in r.screenPositions) {
              expect(v.isFinite, isTrue);
              expect(v.abs(), lessThan(2000));
            }
          }
        }
      }
    });

    test('the part order is always a permutation of the parts', () {
      for (var yaw = 0; yaw < 360; yaw += 7) {
        r.update(
          yaw: yaw * degrees,
          pitch: 0.2,
          cx: 0,
          cy: 0,
          scale: 1,
          explode: (yaw % 50) / 50,
        );
        expect(r.partOrder.toSet().length, model.parts.length);
      }
    });

    test('reuses its buffers and hidden parts are not submitted', () {
      r.update(yaw: 0.4, pitch: 0.1, cx: 0, cy: 0, scale: 1);
      final buffer = r.screenPositions;
      final all = r.visibleTriangles;
      r.visible[model.indexOf('body')] = 0;
      r.update(yaw: 0.4, pitch: 0.1, cx: 0, cy: 0, scale: 1);
      expect(identical(r.screenPositions, buffer), isTrue);
      expect(r.visibleTriangles, lessThan(all));
      r.visible[model.indexOf('body')] = 1;
      r.update(yaw: 0.4, pitch: 0.1, cx: 0, cy: 0, scale: 1);
      expect(r.visibleTriangles, all);
    });

    test('draws onto a canvas', () {
      final recorder = PictureRecorder();
      r
        ..update(yaw: 0.6, pitch: 0.2, cx: 100, cy: 100, scale: 1)
        ..draw(Canvas(recorder));
      recorder.endRecording().dispose();
    });
  });
}
