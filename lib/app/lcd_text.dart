import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../engine/lcd.dart';
import 'tokens.dart';

/// Fills [buffer] for a value. Called while painting: must not allocate.
typedef LcdFormat = void Function(LcdBuffer buffer, double value);

Paint _lit(Color color) => Paint()..color = color;

/// Unlit segments at about 8% of the lit colour.
Paint _ghost(Color color) => Paint()..color = color.withValues(alpha: 0.08);

/// A fixed line of LCD lettering.
class LcdText extends StatelessWidget {
  const LcdText(
    this.text, {
    super.key,
    this.height = 16,
    this.color = KColors.paper,
    this.ghost = true,
    this.letters = false,
    this.semanticsLabel,
  });

  final String text;
  final double height;
  final Color color;
  final bool ghost;

  /// Use the 14-segment ghost (for words) instead of the 7-segment one.
  final bool letters;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final font = LcdFont.of(height);
    final buffer = LcdBuffer.text(text);
    return Semantics(
      label: semanticsLabel ?? text,
      excludeSemantics: true,
      child: CustomPaint(
        size: Size(font.measure(buffer), font.height),
        painter: _LcdPainter(font, buffer, color, ghost, letters, null, null),
      ),
    );
  }
}

/// LCD lettering that follows a number. It repaints when [value] changes
/// without rebuilding, and formats without allocating.
class LcdValue extends StatelessWidget {
  const LcdValue({
    super.key,
    required this.value,
    required this.format,
    required this.cells,
    this.height = 16,
    this.color = KColors.paper,
    this.ghost = true,
  });

  final ValueListenable<double> value;
  final LcdFormat format;

  /// The widest line [format] can produce, in characters. Sets the width.
  final int cells;
  final double height;
  final Color color;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final font = LcdFont.of(height);
    final buffer = LcdBuffer(cells);
    format(buffer, value.value);
    return CustomPaint(
      size: Size(font.measure(buffer), font.height),
      painter: _LcdPainter(font, buffer, color, ghost, false, value, format),
    );
  }
}

class _LcdPainter extends CustomPainter {
  _LcdPainter(
    this.font,
    this.buffer,
    this.color,
    this.ghost,
    this.letters,
    this.value,
    this.format,
  ) : _litPaint = _lit(color),
      _ghostPaint = ghost ? _ghost(color) : null,
      super(repaint: value);

  final LcdFont font;
  final LcdBuffer buffer;
  final Color color;
  final bool ghost, letters;
  final ValueListenable<double>? value;
  final LcdFormat? format;
  final Paint _litPaint;
  final Paint? _ghostPaint;

  @override
  void paint(Canvas canvas, Size size) {
    final v = value;
    if (v != null) {
      buffer.clear();
      format!(buffer, v.value);
    }
    font.paint(
      canvas,
      0,
      0,
      buffer,
      _litPaint,
      ghost: _ghostPaint,
      letters: letters,
    );
  }

  @override
  bool shouldRepaint(_LcdPainter old) =>
      old.font != font ||
      old.color != color ||
      old.ghost != ghost ||
      old.value != value ||
      old.format != format ||
      (value == null && !listEquals(old.buffer.codes, buffer.codes));
}
