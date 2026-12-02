import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'lcd_text.dart';
import 'scope.dart';
import 'tokens.dart';

/// The brand name in LCD lettering. Long-press it to show or hide the HUD.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.height = 18});

  final double height;

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    return Semantics(
      label: Brand.name,
      onLongPressHint: 'Show performance overlay',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () {
          HapticFeedback.lightImpact();
          engine.hudVisible.value = !engine.hudVisible.value;
        },
        child: Padding(
          // A comfortable touch target around small lettering.
          padding: const EdgeInsets.symmetric(vertical: KSpace.m),
          child: LcdText(Brand.name, height: height, letters: true),
        ),
      ),
    );
  }
}
