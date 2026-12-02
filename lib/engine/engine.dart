// The heavy objects, built once and shared by every screen: the model, the
// solid renderer and the point cloud. Screens never build their own. It also
// holds the little state that travels between screens with the product:
// the pose of the hero camera and who is drawing it.

import 'package:flutter/foundation.dart';

import 'camera_model.dart';
import 'mesh.dart';
import 'point_cloud.dart';
import 'renderer.dart';
import 'scene_view.dart';

class KamraEngine {
  KamraEngine({required String wordmark, int points = 15000})
    : model = buildKamra01() {
    renderer = SceneRenderer(model);
    cloud = PointCloud(model, count: points, wordmark: wordmark);
    allParts = Uint8List(model.parts.length)
      ..fillRange(0, model.parts.length, 1);
    lensParts = Uint8List(model.parts.length);
    for (var i = 0; i < model.parts.length; i++) {
      final p = model.parts[i];
      // The throat is the hole in the body, not part of the lens.
      if (p.role != Role.solid && p.name != 'throat') lensParts[i] = 1;
    }
  }

  final Model model;
  late final SceneRenderer renderer;
  late final PointCloud cloud;

  /// Visibility masks for `renderer.visible`: everything, or the lens alone.
  late final Uint8List allParts, lensParts;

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

  /// Items in the bag, as a double so LCD numerals can follow it.
  final ValueNotifier<double> bagCount = ValueNotifier(0);

  /// Whether the debug HUD is showing (long-press the wordmark).
  final ValueNotifier<bool> hudVisible = ValueNotifier(false);
}
