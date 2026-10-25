import 'dart:ui';

import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../engine/lcd.dart';
import '../../engine/scene_view.dart';

/// The splash: the wordmark in LCD lettering, centred on an ink screen.
///
/// iOS shows it as the launch screen (a picture of exactly this, drawn by
/// `test/tools/brand_assets_test.dart`), and the boot's first frame draws
/// the same thing in the same place, so the hand-over cannot be seen. The
/// boot's points then fly in and land on its segments.
abstract final class SplashMark {
  /// Width of the boot's point wordmark, in model millimetres (see
  /// PointCloud), and the part of the screen width it covers.
  static const double modelWidth = 150;
  static const double widthFraction = modelWidth * heroFill / Kamra01.width;

  /// The widest phone in points; the launch picture is drawn for it.
  static const double maxPhoneWidth = 440;

  static final LcdBuffer _text = LcdBuffer.text(Brand.name);
  static final Paint _lit = Paint(), _ghost = Paint();

  // Paper at 65 strengths, so fading never creates a colour per frame.
  static final List<Color> _levels = [
    for (var i = 0; i <= 64; i++) KColors.paper.withValues(alpha: i / 64),
  ];
  static Color _level(double alpha) =>
      _levels[(alpha.clamp(0.0, 1.0) * 64).round()];

  /// The width of a line of lettering one unit tall.
  static double get _unitWidth => LcdFont.of(1).measure(_text);

  /// The mark's size when it is [width] wide.
  static Size sizeFor(double width) => Size(width, width / _unitWidth);

  /// The mark's rectangle on a screen of [screen] size.
  static Rect rectOn(Size screen) {
    final size = sizeFor(screen.width * widthFraction);
    return Rect.fromCenter(
      center: screen.center(Offset.zero),
      width: size.width,
      height: size.height,
    );
  }

  /// Draws the mark [width] wide with its top-left at [topLeft]. [lit] is
  /// how strongly the lit segments show (0 leaves only the faint unlit
  /// ones) and [opacity] fades everything.
  static void paint(
    Canvas canvas,
    Offset topLeft,
    double width, {
    double lit = 1,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    final font = LcdFont.of(width / _unitWidth);
    // Glyph heights snap to a quarter pixel: centre what is left over.
    final dx = (width - font.measure(_text)) / 2;
    _ghost.color = _level(0.08 * opacity);
    _lit.color = _level(lit * opacity);
    font.paint(
      canvas,
      topLeft.dx + dx,
      topLeft.dy,
      _text,
      _lit,
      ghost: _ghost,
      letters: true,
    );
  }
}
