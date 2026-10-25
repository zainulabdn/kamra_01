import 'dart:ui';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';
import '../../engine/scene_view.dart';
import '../scene_layout.dart';
import 'splash.dart';

/// The opening: it starts on the splash (the wordmark in LCD lettering),
/// scattered points fly in and land on its segments, hold, burst, re-form
/// as the camera, and the solid camera fades in over them.
///
/// Plain Dart with no widgets, so a test or a tool can step it frame by
/// frame. [advance] moves the springs, [paint] draws the current state.
class BootSequence {
  BootSequence(this.engine);

  final KamraEngine engine;

  /// Seconds at which the wordmark bursts, the solid camera starts to fade
  /// in, and the whole thing ends.
  static const double burstAt = 1.15;
  static const double fadeAt = 1.9;
  static const double duration = 2.4;

  /// The pose the camera forms in. The next screen starts from it.
  static const double yaw = 28 * degrees;
  static const double pitch = 10 * degrees;

  double time = 0;
  bool _burst = false;

  bool get done => time >= duration;

  /// Puts the points back at their scattered start.
  void reset() {
    time = 0;
    _burst = false;
    engine.hero
      ..yaw = yaw
      ..pitch = pitch
      ..explode = 0;
    engine.cloud
      ..poseProduct(yaw: yaw, pitch: pitch, pivotZ: Kamra01.pivotRest)
      ..snap(engine.cloud.scatter);
  }

  /// Moves the sequence on by [dt] seconds.
  void advance(double dt) {
    final cloud = engine.cloud;
    // Springs get unstable with long steps: split a slow frame in two.
    final steps = dt > 0.02 ? 2 : 1;
    final h = dt / steps;
    for (var s = 0; s < steps; s++) {
      time += h;
      if (time < burstAt) {
        cloud.step(
          h,
          cloud.scatter,
          cloud.wordmark,
          time,
          delaySpan: 0.24,
          stiffness: 125,
          damping: 17,
        );
      } else {
        if (!_burst) {
          _burst = true;
          cloud.kick(430);
        }
        cloud.step(
          h,
          cloud.wordmark,
          cloud.product,
          time - burstAt,
          delaySpan: 0.2,
          stiffness: 110,
          damping: 16,
        );
      }
    }
  }

  static double _smooth(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return t * t * (3 - 2 * t);
  }

  /// How solid the mesh is right now, 0..1.
  double get meshOpacity => _smooth((time - fadeAt) / (duration - fadeAt));

  /// How strongly the splash's lit segments show: they hand over to the
  /// points as the points land on them.
  double get splashLit => 1 - _smooth((time - 0.45) / 0.5);

  /// The splash's faint unlit segments go when the points burst.
  double get splashOpacity => 1 - _smooth((time - burstAt) / 0.35);

  final Placement _word = Placement(), _home = Placement(), _at = Placement();

  /// Draws the current state, with the camera exactly where Home's first
  /// card will draw it (see SceneLayout.home for the two measurements).
  /// [layer] is a paint the caller owns; it is used to fade the solid camera
  /// in as one piece. Allocates nothing.
  void paint(
    Canvas canvas,
    Size size,
    Paint layer,
    List<Color> layerAlphas, {
    double insetTop = 0,
    double bottomReserve = 0,
  }) {
    SceneLayout.home(size, insetTop, bottomReserve, 0, 0, _home);
    // Until the burst the points spell the wordmark where the splash shows
    // it: in the middle of the screen, the same width on every phone. They
    // move to the camera's place on Home while they fly apart.
    _word
      ..cx = size.width / 2
      ..cy = size.height / 2
      ..scale = size.width * heroFill / Kamra01.width;
    _at.lerp(_word, _home, _smooth((time - burstAt) / 0.6));
    final splash = splashOpacity;
    if (splash > 0) {
      final rect = SplashMark.rectOn(size);
      SplashMark.paint(
        canvas,
        rect.topLeft,
        rect.width,
        lit: splashLit,
        opacity: splash,
      );
    }
    final cx = _home.cx, cy = _home.cy, scale = _home.scale;
    final mesh = meshOpacity;
    if (mesh > 0) {
      final fading = mesh < 1;
      if (fading) {
        final level = (mesh * (layerAlphas.length - 1)).round();
        canvas.saveLayer(null, layer..color = layerAlphas[level]);
      }
      engine.renderer
        ..update(
          yaw: yaw,
          pitch: pitch,
          cx: cx,
          cy: cy,
          scale: scale,
          pivotZ: Kamra01.pivotRest,
        )
        ..draw(canvas);
      if (fading) canvas.restore();
    }
    if (mesh < 1) {
      engine.cloud
        ..project(
          cx: _at.cx,
          cy: _at.cy,
          scale: _at.scale,
          // Points take on the lighting of the surface as the camera forms.
          lightMix: _smooth((time - burstAt - 0.1) / 0.5),
        )
        // They fade in over the first moments rather than popping up over
        // the splash.
        ..draw(canvas, opacity: (1 - mesh) * _smooth(time / 0.3));
    }
  }
}
