import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../engine/math3d.dart';
import '../../motion/haptics.dart';
import '../../motion/reveal.dart';
import '../../store/bag.dart';
import '../../store/catalog.dart';

export '../../store/catalog.dart' show formatPrice;

/// Opens the bag: each item, its quantity, the total, and the notice that
/// none of this is for sale. There is deliberately no checkout.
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
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KSpace.l,
            KSpace.l,
            KSpace.l,
            KSpace.m,
          ),
          child: ListenableBuilder(
            listenable: engine.bag,
            builder: (context, _) {
              final bag = engine.bag;
              final lines = bag.lines;
              return Column(
                key: const ValueKey('bag-sheet'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const DecodeText('BAG', style: KType.label),
                      const Spacer(),
                      PopOnRise(
                        value: engine.bagCount,
                        child: LcdValue(
                          value: engine.bagCount,
                          format: _two,
                          cells: 2,
                          height: 14,
                          color: KColors.amber,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KSpace.m),
                  const Divider(),
                  if (lines.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: KSpace.xl),
                      child: RevealText(
                        'Nothing in the bag yet.',
                        style: KType.headline.copyWith(fontSize: 30),
                      ),
                    )
                  else ...[
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: lines.length,
                        separatorBuilder: (_, _) => const Divider(),
                        // The lines rise in one after another as the
                        // sheet comes up.
                        itemBuilder: (context, i) => RevealOnSight(
                          delay: Duration(milliseconds: 120 + 70 * i),
                          distance: 22,
                          child: _LineRow(
                            index: i,
                            line: lines[i],
                            engine: engine,
                          ),
                        ),
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: KSpace.m),
                    Row(
                      children: [
                        const Text('TOTAL', style: KType.label),
                        const Spacer(),
                        // Rolls up and down with every change.
                        RollText(
                          formatPrice(bag.total),
                          textKey: const ValueKey('bag-total'),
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
      ),
    );
  }
}

/// One line of the bag: a live thumbnail, what it is, its price and the
/// quantity buttons.
class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.index,
    required this.line,
    required this.engine,
  });

  final int index;
  final BagLine line;
  final KamraEngine engine;

  @override
  Widget build(BuildContext context) {
    void change(int by) {
      if (engine.bag.change(line, by)) Haptics.toggle();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KSpace.m),
      child: Row(
        children: [
          // Even the thumbnail is drawn live.
          Semantics(
            label: 'Picture of ${line.item.name}',
            child: CustomPaint(
              size: const Size(96, 72),
              painter: _ThumbnailPainter(engine, line),
            ),
          ),
          const SizedBox(width: KSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.item.name,
                  style: KType.headline.copyWith(fontSize: 22),
                ),
                const SizedBox(height: 2),
                Text(
                  line.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KType.label.copyWith(fontSize: 9, letterSpacing: 0.8),
                ),
                const SizedBox(height: KSpace.xs),
                Text(
                  formatPrice(line.unitPrice),
                  style: KType.mono.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          _Stepper(
            key: ValueKey('bag-minus-$index'),
            label: 'Remove one ${line.item.name}',
            minus: true,
            onTap: () => change(-1),
          ),
          Semantics(
            label: 'Quantity ${line.quantity}',
            excludeSemantics: true,
            child: SizedBox(
              width: 28,
              child: RollText(
                line.quantity.toString().padLeft(2, '0'),
                textKey: ValueKey('bag-qty-$index'),
                textAlign: TextAlign.center,
                style: KType.mono,
              ),
            ),
          ),
          _Stepper(
            key: ValueKey('bag-plus-$index'),
            label: 'Add one ${line.item.name}',
            minus: false,
            onTap: () => change(1),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    super.key,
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
      child: PressScale(
        depth: 0.15,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 48,
            child: CustomPaint(painter: _SignPainter(minus)),
          ),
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
      16,
      Paint()
        ..color = KColors.hairline
        ..style = PaintingStyle.stroke,
    );
    final ink = Paint()..color = KColors.paper;
    canvas.drawRect(Rect.fromCenter(center: c, width: 11, height: 1.5), ink);
    if (!minus) {
      canvas.drawRect(Rect.fromCenter(center: c, width: 1.5, height: 11), ink);
    }
  }

  @override
  bool shouldRepaint(_SignPainter oldDelegate) => oldDelegate.minus != minus;
}

/// The item at a fixed three-quarter view, drawn by the same renderers,
/// in the finish and with the lens of this line.
class _ThumbnailPainter extends CustomPainter {
  const _ThumbnailPainter(this.engine, this.line);

  final KamraEngine engine;
  final BagLine line;

  @override
  void paint(Canvas canvas, Size size) {
    engine.art.paint(
      canvas,
      Offset.zero & size,
      line.item,
      yaw: 30 * degrees,
      pitch: 12 * degrees,
      fill: line.item.kind == ItemKind.camera ? 0.92 : 0.86,
      finish: line.finish,
      lens: line.lens,
    );
  }

  @override
  bool shouldRepaint(_ThumbnailPainter oldDelegate) =>
      oldDelegate.engine != engine || oldDelegate.line.key != line.key;
}
