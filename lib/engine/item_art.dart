// Draws any item the store sells, live, by the same renderers as the hero:
// the camera (in any finish, with any lens), a lens on its own, or an
// accessory. Shop tiles, item pages and bag thumbnails all go through it.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../store/catalog.dart';
import 'accessories.dart';
import 'camera_model.dart';
import 'engine.dart';
import 'mesh.dart';
import 'renderer.dart';

/// An accessory model with its renderer and its framing.
class _Accessory {
  _Accessory(this.model) : renderer = SceneRenderer(model) {
    var lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
    final p = model.positions;
    for (var i = 0; i < p.length; i += 3) {
      for (var k = 0; k < 3; k++) {
        lo[k] = math.min(lo[k], p[i + k]);
        hi[k] = math.max(hi[k], p[i + k]);
      }
    }
    center = [for (var k = 0; k < 3; k++) (lo[k] + hi[k]) / 2];
    radius = math.sqrt(
      [for (var k = 0; k < 3; k++) math.pow((hi[k] - lo[k]) / 2, 2)]
          .reduce((a, b) => a + b),
    );
  }

  final Model model;
  final SceneRenderer renderer;
  late final List<double> center;
  late final double radius;
}

class ItemArt {
  ItemArt(this.engine);

  final KamraEngine engine;
  final Map<String, _Accessory> _accessories = {};
  final Uint8List _saved = Uint8List(64);

  _Accessory _accessory(String id) =>
      _accessories[id] ??= _Accessory(kAccessoryModels[id]!());

  /// The renderer that draws [item] (built on first use), for tests and the
  /// HUD.
  SceneRenderer rendererFor(Item item, {int? lens}) => switch (item.kind) {
    ItemKind.camera => engine.variants[lens ?? engine.lens.value].renderer,
    ItemKind.lens => engine.variants[item.lens!].renderer,
    ItemKind.accessory => _accessory(item.id).renderer,
  };

  /// Draws [item] centred in [rect], filling about [fill] of its shorter
  /// side, turned by [yaw] and tipped by [pitch] (radians). For the camera,
  /// [finish] and [lens] choose the variant (the current ones by default).
  /// For a lens, [scale] (pixels per millimetre) overrides the fit, so a
  /// line-up shows the lenses' real sizes.
  /// Allocates nothing once each accessory has been drawn once.
  void paint(
    Canvas canvas,
    Rect rect,
    Item item, {
    required double yaw,
    required double pitch,
    double fill = 0.8,
    int? finish,
    int? lens,
    double? scale,
  }) {
    final side = math.min(rect.width, rect.height);
    final cx = rect.center.dx, cy = rect.center.dy;
    switch (item.kind) {
      case ItemKind.camera:
        final variant = engine.variants[lens ?? engine.lens.value];
        final r = variant.renderer;
        final own = finish != null && finish != engine.finish.value;
        if (own) engine.applyFinish(r, finish);
        // A longer lens makes the camera deeper: pull back a little.
        final depth = 30 + variant.lens.frontZ - Kamra01.frontZ;
        r
          ..visible.setAll(0, variant.allParts)
          ..update(
            yaw: yaw,
            pitch: pitch,
            cx: cx,
            cy: cy,
            scale: side * fill / math.max(Kamra01.width, depth * 1.4),
            pivotZ: Kamra01.pivotRest + (depth - 63.5) / 2,
          )
          ..draw(canvas);
        if (own) engine.applyFinish(r, engine.finish.value);
      case ItemKind.lens:
        final variant = engine.variants[item.lens!];
        final r = variant.renderer;
        final front = variant.lens.frontZ;
        final length = front - Kamra01.frontZ;
        _saved.setAll(0, r.visible);
        r
          ..visible.setAll(0, variant.detachableParts)
          ..update(
            yaw: yaw,
            pitch: pitch,
            cx: cx,
            cy: cy,
            // Long or short, a lens fills its frame by its longer side
            // (unless the caller wants them all to one scale).
            scale: scale ?? side * fill / math.max(54, length * 1.15),
            pivotX: Kamra01.lensX,
            pivotY: Kamra01.lensY,
            pivotZ: (Kamra01.frontZ + front) / 2,
          )
          ..draw(canvas);
        r.visible.setRange(0, r.visible.length, _saved);
      case ItemKind.accessory:
        final a = _accessory(item.id);
        a.renderer
          ..update(
            yaw: yaw,
            pitch: pitch,
            cx: cx,
            cy: cy,
            scale: side * fill / (a.radius * 2),
            pivotX: a.center[0],
            pivotY: a.center[1],
            pivotZ: a.center[2],
          )
          ..draw(canvas);
    }
  }
}
