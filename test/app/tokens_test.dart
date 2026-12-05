import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/tokens.dart';

/// WCAG relative luminance of an opaque colour.
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('every text colour pairing meets 4.5:1', () {
    final pairs = {
      'paper on ink': (KColors.paper, KColors.ink),
      'dim paper on ink': (KColors.paperDim, KColors.ink),
      'amber on ink': (KColors.amber, KColors.ink),
      'ink on amber (primary button)': (KColors.ink, KColors.amber),
      'paper on graphite (toggle thumb)': (KColors.paper, KColors.graphite),
    };
    pairs.forEach((name, pair) {
      expect(
        contrast(pair.$1, pair.$2),
        greaterThanOrEqualTo(4.5),
        reason: name,
      );
    });
    // The text styles only use those colours.
    for (final style in [KType.headline, KType.body, KType.mono, KType.label]) {
      expect([KColors.paper, KColors.paperDim], contains(style.color));
    }
  });

  test(
    'the brand name lives in one place and the notice says it is fiction',
    () {
      expect(Brand.product, '${Brand.name} ${Brand.model}');
      expect(Brand.notice, contains(Brand.name));
      expect(Brand.notice, contains('fictional brand'));
      expect(Brand.notice, contains('Zain ul abideen'));
      expect(Brand.notice, contains('Nothing here is for sale'));
    },
  );
}
