import 'package:flutter/painting.dart';

/// Brand strings. KAMRA is a working name: rename it here and nowhere else.
abstract final class Brand {
  static const String name = 'KAMRA';
  static const String model = '01';
  static const String product = '$name $model';
  static const String notice =
      '$name is a fictional brand. Concept by Zain ul abideen. '
      'Nothing here is for sale.';
}

/// "Darkroom" palette. Amber is the only accent; use it sparingly.
abstract final class KColors {
  static const Color ink = Color(0xFF0A0A0B);
  static const Color graphite = Color(0xFF26262A);
  static const Color paper = Color(0xFFEFEAE0);
  static const Color amber = Color(0xFFFFB000);

  /// Paper at reduced strength for secondary text (still >= 4.5:1 on ink).
  static const Color paperDim = Color(0xFF9C988F);
  static const Color hairline = Color(0xFF2E2E33);
}

abstract final class KSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 40;
  static const double hairline = 1;
}

abstract final class KFonts {
  static const String serif = 'InstrumentSerif';
  static const String mono = 'JetBrainsMono';
}

abstract final class KType {
  /// Large editorial headline, 2-4 words.
  static const TextStyle headline = TextStyle(
    fontFamily: KFonts.serif,
    fontSize: 44,
    height: 1.02,
    letterSpacing: -0.5,
    color: KColors.paper,
  );

  static const TextStyle body = TextStyle(
    fontFamily: KFonts.serif,
    fontSize: 18,
    height: 1.3,
    color: KColors.paper,
  );

  /// Small uppercase technical label, e.g. `01 / OPTICS`.
  static const TextStyle label = TextStyle(
    fontFamily: KFonts.mono,
    fontSize: 11,
    height: 1.4,
    letterSpacing: 1.6,
    fontWeight: FontWeight.w500,
    color: KColors.paperDim,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: KFonts.mono,
    fontSize: 13,
    height: 1.4,
    color: KColors.paper,
  );
}
