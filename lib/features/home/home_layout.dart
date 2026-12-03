import 'package:flutter/widgets.dart';

import '../../app/tokens.dart';
import 'hero_cards.dart';

/// Measurements of the Home card text, shared by everything that needs to
/// know where the product can go: Home itself, the boot that hands over to
/// it, and the product page the camera glides to and from.
abstract final class HomeLayout {
  /// Left and right padding of the card text.
  static const double side = KSpace.l;

  /// Gap under the label, the headline and the copy.
  static const List<double> gaps = [KSpace.s, KSpace.m, KSpace.l, 0];

  /// Height of the button row, and the space under the block for the frame
  /// counter and the progress line.
  static const double buttonRow = 48, underBlock = 76;

  static double _cachedWidth = -1, _cachedScale = -1, _cachedHeight = 0;

  static double _height(
    String text,
    TextStyle style,
    double width,
    TextScaler s,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: s,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  /// How much of the bottom of a screen [width] wide the tallest card's text
  /// takes, counter included, not counting the safe area. Measured from the
  /// real text, so it stays right for narrow screens and larger type.
  static double bottomReserve(double width, TextScaler scaler) {
    final scale = scaler.scale(100);
    if (width == _cachedWidth && scale == _cachedScale) return _cachedHeight;
    final inner = width - 2 * side;
    var tallest = 0.0;
    for (final card in heroCards) {
      final h =
          _height(card.label, KType.label, inner, scaler) +
          _height(card.headline, KType.headline, inner, scaler) +
          _height(card.copy, copyStyle, inner, scaler);
      if (h > tallest) tallest = h;
    }
    _cachedWidth = width;
    _cachedScale = scale;
    return _cachedHeight =
        tallest +
        gaps[0] +
        gaps[1] +
        gaps[2] +
        buttonRow +
        underBlock +
        KSpace.m;
  }

  static final TextStyle copyStyle = KType.body.copyWith(
    color: KColors.paperDim,
  );
}
