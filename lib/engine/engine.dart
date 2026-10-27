// The heavy objects, built once and shared by every screen: the models, the
// solid renderers and the point clouds. Screens never build their own. It
// also holds the little state that travels between screens with the
// product: the pose of the hero camera, who is drawing it, its finish and
// lens, and the bag.

import 'package:flutter/foundation.dart';

import '../store/bag.dart';
import '../store/roll.dart';
import 'camera_model.dart';
import 'finishes.dart';
import 'item_art.dart';
import 'mesh.dart';
import 'point_cloud.dart';
import 'renderer.dart';
import 'scene_view.dart';
import 'wireframe.dart';

/// The camera with one particular lens on it, and everything that draws it.
class CameraVariant {
  CameraVariant(this.lens, {required this.wordmark, required this.points})
    : model = buildKamra01(lens: lens) {
    renderer = SceneRenderer(model)
      ..axisX = Kamra01.lensX
      ..axisY = Kamra01.lensY;
    allParts = Uint8List(model.parts.length)
      ..fillRange(0, model.parts.length, 1);
    lensParts = Uint8List(model.parts.length);
    detachableParts = Uint8List(model.parts.length);
    for (var i = 0; i < model.parts.length; i++) {
      final p = model.parts[i];
      // The throat is the hole in the body, not part of the lens.
      if (p.role != Role.solid && p.name != 'throat') lensParts[i] = 1;
      if (p.detachable) detachableParts[i] = 1;
    }
  }

  final LensSpec lens;
  final Model model;
  late final SceneRenderer renderer;

  /// Visibility masks for `renderer.visible`: everything; the lens with
  /// the sensor behind it (the optical path); the lens as sold, without the
  /// body's sensor.
  late final Uint8List allParts, lensParts, detachableParts;

  final String wordmark;
  final int points;

  /// The point cloud and the wireframe are made the first time they are
  /// needed: most visits only ever see the camera's own lens.
  PointCloud get cloud =>
      _cloud ??= PointCloud(model, count: points, wordmark: wordmark);
  PointCloud? _cloud;

  Wireframe get wire => _wire ??= Wireframe(model);
  Wireframe? _wire;
}

class KamraEngine {
  KamraEngine({required String wordmark, int points = 15000})
    : variants = [
        for (final lens in kLenses)
          CameraVariant(lens, wordmark: wordmark, points: points),
      ] {
    _palette = FinishPalette(variants.first.model);
    // The boot needs the kit lens's points straight away.
    variants[kKitLens].cloud;
    bag.addListener(() => bagCount.value = bag.count.toDouble());
  }

  /// The camera with each lens of the line-up (see kLenses).
  final List<CameraVariant> variants;
  late final FinishPalette _palette;

  /// The lens on the camera, as an index into kLenses.
  final ValueNotifier<int> lens = ValueNotifier(kKitLens);

  /// The camera as it is now, with its current lens.
  CameraVariant get variant => variants[lens.value];

  /// The camera with the lens it comes with.
  CameraVariant get kit => variants[kKitLens];

  Model get model => variant.model;
  SceneRenderer get renderer => variant.renderer;
  PointCloud get cloud => variant.cloud;
  Uint8List get allParts => variant.allParts;
  Uint8List get lensParts => variant.lensParts;
  LensSpec get lensSpec => variant.lens;

  /// Pose of the hero camera. Home turns it slowly; the product page lets
  /// the user spin it. Sharing it is what lets the camera keep its pose when
  /// one screen hands it to the other.
  final ScenePose hero = ScenePose();

  /// Who draws the hero right now, so it is never drawn twice during a
  /// transition: [homeOwnsHero] or [productOwnsHero].
  final ValueNotifier<int> heroOwner = ValueNotifier(homeOwnsHero);
  static const int homeOwnsHero = 0, productOwnsHero = 1;

  /// 0 = solid camera, 1 = point cloud, on the product page.
  final ValueNotifier<double> xray = ValueNotifier(0);

  /// 0 = solid camera, 1 = wireframe, on the product page.
  final ValueNotifier<double> wire = ValueNotifier(0);

  /// True while a lens is being swapped: the swap owns the hero's pose.
  final ValueNotifier<bool> swapping = ValueNotifier(false);

  /// The finish on the camera, as an index into kFinishes.
  final ValueNotifier<int> finish = ValueNotifier(0);

  /// Paints finish [from] blended [t] of the way to [to] on every variant
  /// of the camera, and repaints whatever shows the hero.
  void paintFinish(int from, int to, double t) {
    for (final v in variants) {
      _palette.apply(v.renderer, from, to, t);
    }
    hero.markChanged();
  }

  /// Gives [renderer] (one of the variants') the colours of finish [index]
  /// without touching the others: for a thumbnail of a bag line.
  void applyFinish(SceneRenderer renderer, int index) =>
      _palette.apply(renderer, index, index, 0);

  /// Draws anything the store sells (camera, lens or accessory).
  late final ItemArt art = ItemArt(this);

  /// What is in the bag.
  final Bag bag = Bag();

  /// The film in the camera, for Shoot mode.
  final Roll roll = Roll();

  /// Items in the bag, as a double so LCD numerals can follow it.
  final ValueNotifier<double> bagCount = ValueNotifier(0);

  /// Whether the debug HUD is showing (long-press the wordmark).
  final ValueNotifier<bool> hudVisible = ValueNotifier(false);
}
