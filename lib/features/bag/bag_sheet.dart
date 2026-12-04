import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../engine/math3d.dart';
import '../../motion/haptics.dart';

/// Price of one camera, in rupees. Invented, like everything else here.
const int kUnitPrice = 189000;

/// "PKR 189,000".
String formatPrice(int rupees) {
  final digits = rupees.toString();
  final out = StringBuffer('PKR ');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Opens the bag: the item, its quantity, and the notice that none of this
/// is for sale. There is deliberately no checkout.
Future<void> showBagSheet(BuildContext context) {
  final engine = KamraScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: KColors.ink,
    barrierColor: const Color(0xB3000000),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: KColors.hairline),
    ),
    builder: (context) => KamraScope(engine: engine, child: const BagSheet()),
  );
}

class BagSheet extends StatelessWidget {
  const BagSheet({super.key});

  static void _two(LcdBuffer b, double v) => b.addInt(v.round(), minDigits: 2);

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    void change(int by) {
      final next = (engine.bagCount.value + by).clamp(0, 99).toDouble();
      if (next == engine.bagCount.value) return;
      Haptics.toggle();
      engine.bagCount.value = next;
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KSpace.l,
          KSpace.l,
          KSpace.l,
          KSpace.m,
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: engine.bagCount,
          builder: (context, count, _) {
            final quantity = count.round();
            return Column(
              key: const ValueKey('bag-sheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text('BAG', style: KType.label),
                    const Spacer(),
                    LcdValue(
                      value: engine.bagCount,
                      format: _two,
                      cells: 2,
                      height: 14,
                      color: KColors.amber,
                    ),
                  ],
                ),
                const SizedBox(height: KSpace.m),
                const Divider(),
                const SizedBox(height: KSpace.m),
                if (quantity == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: KSpace.l),
                    child: Text(
                      'Nothing in the bag yet.',
                      style: KType.headline.copyWith(fontSize: 30),
                    ),
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Even the thumbnail is drawn live.
                      Semantics(
                        label: 'Picture of ${Brand.product}',
                        child: CustomPaint(
                          size: const Size(112, 84),
                          painter: _ThumbnailPainter(engine),
                        ),
                      ),
                      const SizedBox(width: KSpace.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              Brand.product,
                              style: KType.headline.copyWith(fontSize: 28),
                            ),
                            const SizedBox(height: KSpace.xs),
                            Text(
                              '35 MM  F/1.4  COMPACT',
                              style: KType.label.copyWith(fontSize: 10),
                            ),
                            const SizedBox(height: KSpace.s),
                            Text(formatPrice(kUnitPrice), style: KType.mono),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KSpace.m),
                  Row(
                    children: [
                      const Text('QUANTITY', style: KType.label),
                      const Spacer(),
                      _Stepper(
                        label: 'Remove one',
                        minus: true,
                        onTap: () => change(-1),
                      ),
                      Semantics(
                        label: 'Quantity $quantity',
                        excludeSemantics: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KSpace.m,
                          ),
                          child: LcdValue(
                            value: engine.bagCount,
                            format: _two,
                            cells: 2,
                            height: 18,
                          ),
                        ),
                      ),
                      _Stepper(
                        label: 'Add one',
                        minus: false,
                        onTap: () => change(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: KSpace.m),
                  const Divider(),
                  const SizedBox(height: KSpace.m),
                  Row(
                    children: [
                      const Text('TOTAL', style: KType.label),
                      const Spacer(),
                      Text(
                        formatPrice(kUnitPrice * quantity),
                        key: const ValueKey('bag-total'),
                        style: KType.mono.copyWith(fontSize: 16),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: KSpace.l),
                Text(
                  Brand.notice,
                  key: const ValueKey('bag-notice'),
                  style: KType.body.copyWith(
                    fontSize: 15,
                    color: KColors.paperDim,
                  ),
                ),
                const SizedBox(height: KSpace.l),
                Center(
                  child: KPill(
                    key: const ValueKey('bag-close'),
                    label: 'Close',
                    primary: false,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.minus,
    required this.onTap,
  });

  final String label;
  final bool minus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: ValueKey(minus ? 'bag-minus' : 'bag-plus'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: CustomPaint(painter: _SignPainter(minus)),
        ),
      ),
    );
  }
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.minus);

  final bool minus;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      18,
      Paint()
        ..color = KColors.hairline
        ..style = PaintingStyle.stroke,
    );
    final ink = Paint()..color = KColors.paper;
    canvas.drawRect(Rect.fromCenter(center: c, width: 12, height: 1.5), ink);
    if (!minus) {
      canvas.drawRect(Rect.fromCenter(center: c, width: 1.5, height: 12), ink);
    }
  }

  @override
  bool shouldRepaint(_SignPainter oldDelegate) => oldDelegate.minus != minus;
}

/// The camera at a fixed three-quarter view, drawn by the same renderer.
class _ThumbnailPainter extends CustomPainter {
  const _ThumbnailPainter(this.engine);

  final KamraEngine engine;

  @override
  void paint(Canvas canvas, Size size) {
    engine.renderer
      ..update(
        yaw: 30 * degrees,
        pitch: 12 * degrees,
        cx: size.width / 2,
        cy: size.height / 2,
        scale: size.width * 0.74 / Kamra01.width,
        pivotZ: Kamra01.pivotRest,
      )
      ..draw(canvas);
  }

  @override
  bool shouldRepaint(_ThumbnailPainter oldDelegate) =>
      oldDelegate.engine != engine;
}
