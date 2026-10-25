import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/mesh.dart';

import 'mesh_checks.dart';

void main() {
  // Every lens in the line-up has to obey the same rules: they share the
  // keyer, so its guarantees only hold if each lens is built the same way.
  for (final lens in kLenses) {
    group('with the ${lens.label}', () => _checks(buildKamra01(lens: lens)));
  }
}

void _checks(Model model) {
  /// Part names in draw order for an eye at the given model-space position.
  List<String> orderFor(double ex, double ey, double ez, {double explode = 0}) {
    final n = model.parts.length;
    final k1 = Float64List(n), k2 = Float64List(n);
    model.keyer(model, ex, ey, ez, explode, 0, k1, k2);
    final order = List<int>.generate(n, (i) => i)
      ..sort((a, b) {
        final c = k1[a].compareTo(k1[b]);
        return c != 0 ? c : k2[a].compareTo(k2[b]);
      });
    return [for (final i in order) model.parts[i].name];
  }

  void expectBefore(List<String> order, String first, String second) {
    final a = order.indexOf(first), b = order.indexOf(second);
    expect(a, isNonNegative, reason: 'no part named $first');
    expect(b, isNonNegative, reason: 'no part named $second');
    expect(a, lessThan(b), reason: '"$first" must be drawn before "$second"');
  }

  test('stays inside the triangle and index budgets', () {
    expect(model.triangleCount, lessThanOrEqualTo(12000));
    expect(model.vertexCount, lessThanOrEqualTo(65536));
    expect(model.parts.map((p) => p.name).toSet().length, model.parts.length);
  });

  test('every part is well formed', () {
    for (final p in model.parts) {
      expect(p.mesh.triangleCount, greaterThan(0), reason: p.name);
      expectConsistentWinding(p.mesh, reason: p.name);
      expectUnitNormals(p.mesh, reason: p.name);
    }
  });

  test('parts sit on the correct side of their zone plane', () {
    for (final p in model.parts) {
      final (y0, y1) = extent(p.mesh, 1);
      final (x0, x1) = extent(p.mesh, 0);
      switch (p.zone) {
        case Zone.base:
          expect(p.minZ, greaterThanOrEqualTo(Kamra01.backZ - 1e-4));
          expect(p.maxZ, lessThanOrEqualTo(Kamra01.frontZ + 1e-4));
          expect(y1, lessThanOrEqualTo(Kamra01.topY + 1e-4));
        case Zone.front:
          expect(
            p.minZ,
            greaterThanOrEqualTo(Kamra01.frontZ - 1e-4),
            reason: p.name,
          );
          expect(y1, lessThanOrEqualTo(Kamra01.topY), reason: p.name);
        case Zone.back:
          expect(
            p.maxZ,
            lessThanOrEqualTo(Kamra01.backZ + 1e-4),
            reason: p.name,
          );
          expect(y1, lessThanOrEqualTo(Kamra01.topY), reason: p.name);
        case Zone.top:
          expect(y0, greaterThanOrEqualTo(Kamra01.topY - 1e-4), reason: p.name);
      }
      if (p.zone != Zone.base) {
        expect(x0, greaterThanOrEqualTo(p.slabMin - 1e-3), reason: p.name);
        expect(x1, lessThanOrEqualTo(p.slabMax + 1e-3), reason: p.name);
      }
    }
  });

  test(
    'groups in one zone never share an X slab unless they are one group',
    () {
      for (final a in model.parts) {
        for (final b in model.parts) {
          if (a.zone != b.zone || a.zone == Zone.base) continue;
          final same = a.slabMin == b.slabMin && a.slabMax == b.slabMax;
          final apart = a.slabMax < b.slabMin || b.slabMax < a.slabMin;
          expect(same || apart, isTrue, reason: '${a.name} / ${b.name}');
        }
      }
    },
  );

  test('at rest every piece of glass sits wholly inside one ring', () {
    final rings = model.parts.where((p) => p.role == Role.hull).toList();
    for (final c in model.parts.where((p) => p.role == Role.content)) {
      expect(
        rings.any((r) => r.minZ < c.minZ && c.maxZ < r.maxZ),
        isTrue,
        reason:
            '${c.name} (${c.minZ}..${c.maxZ}) straddles two rings, which '
            'cannot be drawn in a correct order from the side',
      );
    }
  });

  test('glass has a thin rim and clears each bore it slides through', () {
    // Squared distance from the lens axis.
    double r2(Part p, int i) {
      final x = p.mesh.positions[i] - Kamra01.lensX;
      final y = p.mesh.positions[i + 1] - Kamra01.lensY;
      return x * x + y * y;
    }

    double bore(Part inner) => math.sqrt(
      [for (var i = 0; i < inner.mesh.positions.length; i += 3) r2(inner, i)]
          .reduce(math.min),
    );

    final inners = model.parts.where((p) => p.role == Role.inner).toList();
    for (final c in model.parts.where((p) => p.surface == Surface.glass)) {
      final widest = [
        for (var i = 0; i < c.mesh.positions.length; i += 3) r2(c, i),
      ].reduce(math.max);
      var rimLo = double.infinity, rimHi = -double.infinity;
      for (var i = 0; i < c.mesh.positions.length; i += 3) {
        if (r2(c, i) < widest * 0.998) continue;
        rimLo = math.min(rimLo, c.mesh.positions[i + 2]);
        rimHi = math.max(rimHi, c.mesh.positions[i + 2]);
      }
      expect(c.anchorZ, closeTo((rimLo + rimHi) / 2, 1e-4), reason: c.name);
      expect(rimHi - rimLo, lessThanOrEqualTo(1.0001), reason: c.name);

      // Rings whose end planes this glass crosses on the way out, plus the
      // ring it rests in.
      for (final ring in inners) {
        bool inside(double t) {
          final a = c.anchorZ + c.explode * t;
          return a > ring.minZ + ring.explode * t &&
              a < ring.maxZ + ring.explode * t;
        }

        if (!inside(0) && !inside(0.5) && !inside(1)) continue;
        // Rule from the note in camera_model: clearance >= 1.9 x rim.
        final clearance = bore(ring) - math.sqrt(widest);
        expect(
          clearance,
          greaterThanOrEqualTo(1.9 * (rimHi - rimLo) - 1e-3),
          reason: '${c.name} in ${ring.name}: clearance $clearance',
        );
      }
    }
  });

  test('stacked plates flip at the plane where they meet', () {
    final outside = orderFor(-100, 0, -430);
    expectBefore(outside, 'rear screen bezel', 'rear screen');
    expectBefore(outside, 'eyepiece', 'eyepiece glass');
    // Level with the back of the body, the eye is on the body's side of
    // both planes: the plate touching the body is now the nearer one.
    final grazing = orderFor(-420, -190, 8);
    expectBefore(grazing, 'rear screen', 'rear screen bezel');
    expectBefore(grazing, 'eyepiece glass', 'eyepiece');
    // Above the top plate but below the top of the collar: the collar is
    // on the eye's side of the plane between it and the button.
    final level = orderFor(-200, 41, 400);
    expectBefore(level, 'top plate', 'shutter collar');
    expectBefore(level, 'shutter button', 'shutter collar');
    expectBefore(orderFor(-200, 60, 400), 'shutter collar', 'shutter button');
  });

  test('stacked plates touch without overlapping', () {
    Part part(String name) => model.parts[model.indexOf(name)];
    for (final (lower, upper, axis) in [
      ('viewfinder frame', 'viewfinder glass', 2),
      ('rear screen bezel', 'rear screen', 2),
      ('eyepiece', 'eyepiece glass', 2),
      ('shutter collar', 'shutter button', 1),
    ]) {
      final a = extent(part(lower).mesh, axis),
          b = extent(part(upper).mesh, axis);
      final plane = part(lower).stackPlane;
      expect(part(upper).stackPlane, plane);
      // One of each pair ends exactly where the other starts, at the plane.
      final touch = part(lower).zone == Zone.back ? (a.$1, b.$2) : (a.$2, b.$1);
      expect(touch.$1, closeTo(plane, 1e-4), reason: lower);
      expect(touch.$2, closeTo(plane, 1e-4), reason: upper);
    }
  });

  test('explode distances grow from the back of the lens to the front', () {
    final lens = model.parts.where((p) => p.role != Role.solid).toList()
      ..sort((a, b) => (a.minZ + a.maxZ).compareTo(b.minZ + b.maxZ));
    for (var i = 1; i < lens.length; i++) {
      // Rings overlap the glass inside them at rest, so compare like with
      // like: glass against glass, rings against rings.
      for (var j = 0; j < i; j++) {
        final a = lens[j], b = lens[i];
        if ((a.role == Role.content) != (b.role == Role.content)) continue;
        expect(
          a.explode,
          lessThanOrEqualTo(b.explode),
          reason: '${a.name} / ${b.name}',
        );
      }
    }
    // Fully exploded, nothing overlaps along the axis any more.
    final spans = [
      for (final p in lens)
        if (p.role != Role.inner && p.name != 'throat')
          (p.name, p.minZ + p.explode, p.maxZ + p.explode, p.explode),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    for (var i = 1; i < spans.length; i++) {
      if (spans[i].$4 == spans[i - 1].$4) continue; // travel together
      expect(
        spans[i].$2,
        greaterThan(spans[i - 1].$3),
        reason: '${spans[i - 1].$1} / ${spans[i].$1}',
      );
    }
  });

  group('draw order', () {
    test('from the front: body, then what is attached to its front', () {
      final o = orderFor(0, 0, 460);
      expectBefore(o, 'rear screen', 'body');
      expectBefore(o, 'body', 'grip');
      expectBefore(o, 'body', 'mount');
      expectBefore(o, 'viewfinder frame', 'viewfinder glass');
      expectBefore(o, 'throat', 'sensor');
      expectBefore(o, 'mount', 'focus ring');
      expectBefore(o, 'focus ring', 'aperture ring');
      expectBefore(o, 'aperture ring', 'front barrel');
      expectBefore(o, 'front barrel', 'accent ring');
      expectBefore(o, 'accent ring', 'filter ring');
      // Where two rings touch, the far ring's hull comes before the near
      // ring's inside wall (the near ring hides the far ring's front lip).
      expectBefore(o, 'focus ring', 'aperture ring inner');
      expectBefore(o, 'aperture ring', 'front barrel inner');
      expectBefore(o, 'front barrel', 'accent ring inner');
      expectBefore(o, 'accent ring', 'filter ring inner');
    });

    test('glass is drawn between the inside wall and hull of its ring', () {
      final o = orderFor(120, 60, 420);
      expectBefore(o, 'filter ring inner', 'element 1');
      expectBefore(o, 'element 1', 'filter ring');
      expectBefore(o, 'front barrel inner', 'element 2');
      expectBefore(o, 'element 2', 'front barrel');
      expectBefore(o, 'element 2', 'element 1');
      expectBefore(o, 'iris', 'element 2');
      expectBefore(o, 'aperture ring inner', 'iris');
      expectBefore(o, 'iris', 'aperture ring');
      expectBefore(o, 'element 5', 'element 4');
      expectBefore(o, 'element 4', 'element 3');
      expectBefore(o, 'element 3', 'focus ring');
      expectBefore(o, 'sensor', 'element 5');
    });

    test('exploded: each part is its own slab along the axis', () {
      final o = orderFor(250, 120, 700, explode: 1);
      const backToFront = [
        'throat',
        'sensor',
        'mount',
        'element 5',
        'element 4',
        'element 3',
        'focus ring inner',
        'focus ring',
        'iris',
        'aperture ring inner',
        'aperture ring',
        'element 2',
        'front barrel inner',
        'front barrel',
        'accent ring',
        'filter ring',
        'element 1',
      ];
      for (var i = 1; i < backToFront.length; i++) {
        expectBefore(o, backToFront[i - 1], backToFront[i]);
      }
    });

    test('from behind: the lens first, the back of the body last', () {
      final o = orderFor(-150, 40, -430);
      expectBefore(o, 'front barrel', 'body');
      expectBefore(o, 'grip', 'body');
      expectBefore(o, 'body', 'rear screen bezel');
      expectBefore(o, 'rear screen bezel', 'rear screen');
      expectBefore(o, 'eyepiece', 'eyepiece glass');
      // Seen from behind the lens, the front of the barrel is furthest.
      expectBefore(o, 'front barrel', 'focus ring');
      expectBefore(o, 'focus ring', 'mount');
    });

    test('side on: the group nearer the eye is drawn later', () {
      final right = orderFor(440, 30, 120);
      expectBefore(right, 'grip', 'front barrel');
      expectBefore(right, 'front barrel', 'viewfinder frame');
      expectBefore(right, 'shutter collar', 'mode dial');
      final left = orderFor(-440, 30, 120);
      expectBefore(left, 'viewfinder frame', 'front barrel');
      expectBefore(left, 'front barrel', 'grip');
      expectBefore(left, 'mode dial', 'shutter collar');
    });

    test('top plate controls follow the eye above or below the plate', () {
      final above = orderFor(0, 190, 420);
      expectBefore(above, 'body', 'top plate');
      expectBefore(above, 'top plate', 'mode dial');
      expectBefore(above, 'shutter collar', 'shutter button');
      expectBefore(above, 'front barrel', 'hot shoe');
      final below = orderFor(0, -190, 420);
      expectBefore(below, 'top plate', 'body');
      expectBefore(below, 'mode dial', 'top plate');
      expectBefore(below, 'shutter button', 'shutter collar');
    });
  });
}
