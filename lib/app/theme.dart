import 'package:flutter/material.dart';

import 'tokens.dart';

/// The single dark theme used by the whole app.
ThemeData buildKamraTheme() {
  const scheme = ColorScheme.dark(
    surface: KColors.ink,
    onSurface: KColors.paper,
    primary: KColors.amber,
    onPrimary: KColors.ink,
    secondary: KColors.paper,
    onSecondary: KColors.ink,
    surfaceContainer: KColors.graphite,
    outline: KColors.hairline,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: KColors.ink,
    fontFamily: KFonts.serif,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerTheme: const DividerThemeData(
      color: KColors.hairline,
      thickness: KSpace.hairline,
      space: KSpace.hairline,
    ),
    textTheme: const TextTheme(
      displayLarge: KType.headline,
      bodyMedium: KType.body,
      labelSmall: KType.label,
    ),
  );
}
