import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/tokens.dart';
import '../../engine/lcd.dart';
import '../../motion/reveal.dart';

/// One line of the specification grid. Every figure is invented.
class Spec {
  const Spec(
    this.label,
    this.value,
    this.unit, {
    this.decimals = 0,
    this.prefix = '',
  });

  final String label, unit, prefix;
  final double value;
  final int decimals;

  /// As read by a screen reader.
  String get spoken =>
      '$label: $prefix${value.toStringAsFixed(decimals)} $unit'.trim();
}

const List<Spec> kSpecs = [
  Spec('SENSOR', 24, 'MP'),
  Spec('FOCAL LENGTH', 35, 'MM'),
  Spec('APERTURE', 1.4, 'MAX', decimals: 1, prefix: 'f/'),
  Spec('IRIS', 9, 'BLADES'),
  Spec('GLASS', 5, 'ELEMENTS'),
  Spec('SHUTTER', 4000, '1/S'),
  Spec('FINDER', 0.72, 'X', decimals: 2),
  Spec('WEIGHT', 412, 'G'),
];

/// The specification grid: two columns of LCD figures that count up from
/// zero the first time [count] runs.
class SpecsSection extends StatelessWidget {
  const SpecsSection({super.key, required this.count});

  /// 0..1 as the figures count up to their values.
  final ValueListenable<double> count;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: KColors.ink,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KSpace.l,
          KSpace.xl,
          KSpace.l,
          KSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const DecodeText('04 / SPECS', style: KType.label),
            const SizedBox(height: KSpace.s),
            RevealText(
              'The numbers.',
              style: KType.headline.copyWith(fontSize: 34),
              delay: const Duration(milliseconds: 80),
            ),
            const SizedBox(height: KSpace.l),
            const Divider(),
            for (var row = 0; row < kSpecs.length; row += 2) ...[
              RevealOnSight(
                delay: Duration(milliseconds: 140 + 35 * row),
                distance: 20,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _SpecCell(kSpecs[row], count)),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: KColors.hairline,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: KSpace.m),
                          child: _SpecCell(kSpecs[row + 1], count),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
            ],
            const SizedBox(height: KSpace.l),
            RevealText(
              Brand.notice,
              style: KType.body.copyWith(fontSize: 15, color: KColors.paperDim),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpecCell extends StatelessWidget {
  const _SpecCell(this.spec, this.count);

  final Spec spec;
  final ValueListenable<double> count;

  @override
  Widget build(BuildContext context) {
    // Characters in the final figure, which fixes the width from the start.
    final cells =
        spec.prefix.length + spec.value.toStringAsFixed(spec.decimals).length;
    return Semantics(
      label: spec.spoken,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(spec.label, style: KType.label),
            const SizedBox(height: KSpace.s),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                LcdValue(
                  key: ValueKey('spec-${spec.label}'),
                  value: count,
                  cells: cells,
                  height: 26,
                  format: (LcdBuffer b, double t) {
                    // Ease out, so the last digits settle slowly.
                    final eased = 1 - (1 - t) * (1 - t) * (1 - t);
                    b.addText(spec.prefix);
                    if (spec.decimals == 0) {
                      b.addInt(
                        (spec.value * eased).round(),
                        minDigits: spec.value.round().toString().length,
                      );
                    } else {
                      b.addFixed(spec.value * eased, decimals: spec.decimals);
                    }
                  },
                ),
                const SizedBox(width: KSpace.s),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    spec.unit,
                    style: KType.label.copyWith(fontSize: 10),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
