import 'dart:typed_data';
import 'dart:ui';

import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';

/// One caption of the exploded view: shown while the scrub is in its range,
/// and the parts it talks about stay lit while the rest dims.
class ExplodedCaption {
  const ExplodedCaption(this.title, this.body, this.parts);

  final String title, body;
  final List<String> parts;
}

/// Front of the lens to the back, in the order the scrub visits them.
const List<ExplodedCaption> explodedCaptions = [
  ExplodedCaption(
    'Front element',
    'The first glass the light meets, set deep to keep flare out.',
    ['element 1', 'filter ring', 'accent ring'],
  ),
  ExplodedCaption(
    'Focus group',
    'One ring moves one group. A quarter turn goes from near to far.',
    ['element 2', 'front barrel', 'focus ring'],
  ),
  ExplodedCaption(
    'Nine-blade iris',
    'Nine curved blades keep highlights round all the way to f/16.',
    ['iris', 'aperture ring'],
  ),
  ExplodedCaption(
    'Rear group',
    'Three elements flatten the image before it lands.',
    ['element 3', 'element 4', 'element 5', 'mount'],
  ),
  ExplodedCaption(
    'Sensor',
    'Twenty-four megapixels, sitting right behind the glass.',
    ['sensor'],
  ),
];

/// The exploded lens as a pure function of scrub progress: where the camera
/// sits, how it is turned, how far apart the parts are, and which of them
/// are lit. Nothing here depends on time, so it follows the scroll exactly.
class ExplodedView {
  ExplodedView(this.engine) {
    final parts = engine.model.parts;
    _group = Uint8List(parts.length)..fillRange(0, parts.length, 255);
    for (var c = 0; c < explodedCaptions.length; c++) {
      for (final name in explodedCaptions[c].parts) {
        for (var i = 0; i < parts.length; i++) {
          // "focus ring" also claims "focus ring inner".
          if (parts[i].name == name || parts[i].name == '$name inner') {
            _group[i] = c;
          }
        }
      }
    }
  }

  final KamraEngine engine;
  late final Uint8List _group;

  /// The scrub lasts this many screen heights of scrolling.
  static const double scrubScreens = 1.7;

  /// How much the lens parts a caption does not mention are dimmed, how
  /// much the body is (it stays in the picture but is not the subject), and
  /// how much the parts a caption does mention are brightened.
  static const double _dim = 0.34, _bodyDim = 0.12, _lift = 0.22;

  static double _smooth(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return t * t * (3 - 2 * t);
  }

  /// How strongly caption [index] shows at [progress]: 1 inside its fifth of
  /// the scrub, fading over a short distance at each end. The first and last
  /// stay on at the very ends.
  static double captionWeight(int index, double progress) {
    const n = 5, fade = 0.035;
    final from = index / n, to = (index + 1) / n;
    final rise = index == 0 ? 1.0 : _smooth((progress - from + fade) / fade);
    final fall = index == n - 1 ? 1.0 : _smooth((to - progress) / fade);
    return rise < fall ? rise : fall;
  }

  /// Draws the exploded camera at [progress] with the top of its section at
  /// [top] on screen. Allocates nothing.
  ///
  /// It starts as the whole camera, face on. As the parts separate the view
  /// swings round to three-quarters, tips the lens axis up the screen's
  /// diagonal (the long way across a phone held upright) and moves in on the
  /// lens, leaving the body in the lower corner.
  void paint(Canvas canvas, Size size, double progress, double top) {
    update(size, progress, top);
    engine.renderer.draw(canvas);
  }

  /// The transform and ordering half of [paint], without drawing.
  void update(Size size, double progress, double top) {
    final renderer = engine.renderer;
    final gain = renderer.gain, group = _group;
    final turn = _smooth(progress / 0.4);
    // Dimming starts only once the parts have begun to separate.
    final separated = _smooth(progress / 0.08);
    for (var i = 0; i < gain.length; i++) {
      final g = group[i];
      if (g == 255) {
        gain[i] = 1 - _bodyDim * separated;
      } else {
        final lit = captionWeight(g, progress);
        gain[i] = 1 + separated * (_lift * lit - _dim * (1 - lit));
      }
    }
    // A longer lens than the 35 makes the opened-up lens longer too: frame
    // it a little wider and keep its middle in the middle.
    final extra = engine.lensSpec.frontZ - kLenses[kKitLens].frontZ;
    final fit = 200 / (200 + extra * (0.4 + 0.6 * progress));
    renderer.update(
      yaw: lerpDouble(24, 55, turn) * degrees,
      pitch: lerpDouble(10, 15, turn) * degrees,
      roll: lerpDouble(0, 52, turn) * degrees,
      explode: progress,
      cx: size.width * 0.5,
      cy: top + size.height * lerpDouble(0.4, 0.43, turn),
      scale: size.width / Kamra01.width * lerpDouble(0.8, 0.97, progress) * fit,
      pivotX: Kamra01.lensX * turn,
      pivotY: Kamra01.lensY * turn,
      pivotZ: lerpDouble(Kamra01.pivotRest, 118, progress) + extra / 2,
      distance: lerpDouble(460, 820, progress),
    );
    gain.fillRange(0, gain.length, 1);
  }
}
