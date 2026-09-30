import 'package:flutter/material.dart';

import '../engine/lcd.dart';
import '../motion/reveal.dart';
import 'lcd_text.dart';
import 'scope.dart';
import 'tokens.dart';

/// The pill button used across the app. Primary is the one amber fill.
class KPill extends StatelessWidget {
  const KPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      child: PressScale(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: KSpace.l),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: primary ? KColors.amber : null,
              shape: StadiumBorder(
                side: primary
                    ? BorderSide.none
                    : const BorderSide(color: KColors.hairline),
              ),
            ),
            child: Text(
              label.toUpperCase(),
              style: KType.label.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: primary ? KColors.ink : KColors.paper,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bag button in the top bar, with its count in LCD numerals.
class BagPill extends StatelessWidget {
  const BagPill({super.key, required this.onPressed});

  final VoidCallback onPressed;

  static void _format(LcdBuffer buffer, double value) =>
      buffer.addInt(value.round(), minDigits: 2);

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    return Semantics(
      button: true,
      label: 'Bag',
      excludeSemantics: true,
      child: PressScale(
        child: GestureDetector(
          key: const ValueKey('bag-pill'),
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: KSpace.m),
            decoration: const ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: KColors.hairline)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('BAG', style: KType.label.copyWith(color: KColors.paper)),
                const SizedBox(width: KSpace.s),
                // The count jumps when something lands in the bag.
                PopOnRise(
                  value: engine.bagCount,
                  child: LcdValue(
                    value: engine.bagCount,
                    format: _format,
                    cells: 2,
                    height: 13,
                    color: KColors.amber,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A left-pointing chevron drawn with two lines (the app ships no icon font).
class BackChevron extends StatelessWidget {
  const BackChevron({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Back',
      child: PressScale(
        depth: 0.12,
        child: GestureDetector(
          key: const ValueKey('back'),
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: const SizedBox(
            width: 48,
            height: 48,
            child: CustomPaint(painter: _ChevronPainter()),
          ),
        ),
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = KColors.paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final c = size.center(Offset.zero);
    canvas.drawPath(
      Path()
        ..moveTo(c.dx + 3 - 12, c.dy - 8)
        ..lineTo(c.dx - 5 - 12, c.dy)
        ..lineTo(c.dx + 3 - 12, c.dy + 8),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) => false;
}
