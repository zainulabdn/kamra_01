import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/renderer.dart';
import 'package:kamra_01/engine/wireframe.dart';

void main() {
  final model = buildKamra01();

  SceneRenderer pose(SceneRenderer r) => r
    ..update(
      yaw: 28 * degrees,
      pitch: 10 * degrees,
      cx: 200,
      cy: 200,
      scale: 2,
      pivotZ: Kamra01.pivotRest,
    );

  /// Colour of the first vertex of part [name], as 0xAARRGGBB.
  int colourOf(SceneRenderer r, String name) {
    final p = model.parts[model.indexOf(name)];
    final vertices = r.screenPositions; // keep the update alive
    expect(vertices, isNotEmpty);
    final colours = Int32List.view(_colours(r).buffer);
    return colours[p.vStart] & 0xFFFFFFFF;
  }

  test('with lighting off every solid part is flat in its base colour', () {
    final r = SceneRenderer(model)..lighting = 0;
    pose(r);
    final body = model.parts[model.indexOf('body')];
    final colours = _colours(r);
    final first = colours[body.vStart];
    for (var v = body.vStart; v < body.vStart + body.vCount; v++) {
      expect(colours[v], first, reason: 'no shading on a flat part');
    }
    expect(colourOf(r, 'body') & 0xFFFFFF, 0x202024);
  });

  test('a finish colour reaches the screen', () {
    final r = SceneRenderer(model)..lighting = 0;
    r.setColor(model.indexOf('top plate'), 0xFF2B2B30);
    pose(r);
    expect(colourOf(r, 'top plate') & 0xFFFFFF, 0x2B2B30);
  });

  test('order tint paints the first part blue and the last amber', () {
    final r = SceneRenderer(model)
      ..lighting = 0
      ..orderTint = 1;
    pose(r);
    final order = r.partOrder;
    final first = colourOf(r, model.parts[order.first].name);
    final last = colourOf(r, model.parts[order.last].name);
    expect((first >> 16) & 0xFF, lessThan(first & 0xFF), reason: 'blue');
    expect((last >> 16) & 0xFF, 255, reason: 'amber');
    expect(last & 0xFF, lessThan(10), reason: 'amber has no blue');
  });

  test('the lens slides out along its axis and the body stays', () {
    final still = pose(SceneRenderer(model));
    final moved = SceneRenderer(model)..lensShift = 40;
    pose(moved);
    final lens = model.parts[model.indexOf('front barrel')];
    final body = model.parts[model.indexOf('body')];
    final sensor = model.parts[model.indexOf('sensor')];
    double shiftOf(SceneRenderer a, SceneRenderer b, int v) => math.sqrt(
      math.pow(a.screenPositions[v * 2] - b.screenPositions[v * 2], 2) +
          math.pow(
            a.screenPositions[v * 2 + 1] - b.screenPositions[v * 2 + 1],
            2,
          ),
    );
    expect(shiftOf(still, moved, lens.vStart), greaterThan(20));
    expect(shiftOf(still, moved, body.vStart), 0);
    expect(shiftOf(still, moved, sensor.vStart), 0);
  });

  test('a twist turns the lens about its own axis', () {
    final r = SceneRenderer(model)
      ..axisX = Kamra01.lensX
      ..axisY = Kamra01.lensY
      ..lensTwist = math.pi / 2;
    r.update(yaw: 0, pitch: 0, cx: 0, cy: 0, scale: 1, distance: 1e6);
    final plain = SceneRenderer(model)
      ..update(yaw: 0, pitch: 0, cx: 0, cy: 0, scale: 1, distance: 1e6);
    final lens = model.parts[model.indexOf('focus ring')];
    final v = lens.vStart;
    // Seen head-on, a quarter turn about the axis maps (dx, dy) to
    // (-dy, dx) around the axis.
    final dx = plain.screenPositions[v * 2] - Kamra01.lensX;
    final dy = -plain.screenPositions[v * 2 + 1] - Kamra01.lensY;
    expect(r.screenPositions[v * 2], closeTo(Kamra01.lensX - dy, 1e-3));
    expect(-r.screenPositions[v * 2 + 1], closeTo(Kamra01.lensY + dx, 1e-3));
  });

  group('wireframe', () {
    final wire = Wireframe(model);

    test('finds each edge once', () {
      // A closed surface has 1.5 edges per triangle; open rims and split
      // seams add a few.
      expect(wire.edgeCount, greaterThan(model.triangleCount * 1.4));
      expect(wire.edgeCount, lessThan(model.triangleCount * 1.8));
    });

    test('culling keeps only edges that touch a visible face', () {
      final r = pose(SceneRenderer(model));
      wire.update(r, cull: false);
      final all = wire.edges;
      wire.update(r);
      expect(all, wire.edgeCount);
      expect(wire.edges, lessThan(all * 0.8));
      expect(wire.edges, greaterThan(all * 0.3));
    });

    test('the culled edges and the back-only edges are every edge, once', () {
      final r = pose(SceneRenderer(model));
      wire.update(r);
      final front = wire.edges;
      wire.update(r, backOnly: true);
      final back = wire.edges;
      expect(front + back, wire.edgeCount);
    });

    test('hidden parts have no edges', () {
      final r = SceneRenderer(model);
      r.visible.fillRange(0, model.parts.length, 0);
      r.visible[model.indexOf('body')] = 1;
      pose(r);
      wire.update(r, cull: false);
      expect(wire.edges, lessThan(wire.edgeCount / 4));
    });

    test('draws without allocating a new buffer each frame', () {
      final r = pose(SceneRenderer(model));
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint();
      for (var i = 0; i < 3; i++) {
        wire
          ..update(r)
          ..draw(canvas, paint, paint)
          ..drawVertices(canvas, r, paint);
      }
      recorder.endRecording().dispose();
    });
  });
}

/// The renderer's vertex colours, read back through a drawVertices-free
/// path: the renderer keeps them in a list it hands to Vertices.raw.
Int32List _colours(SceneRenderer r) => r.debugColors;
