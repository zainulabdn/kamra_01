import 'package:flutter/widgets.dart';

import '../engine/engine.dart';

/// Hands the shared [KamraEngine] down the widget tree.
class KamraScope extends InheritedWidget {
  const KamraScope({super.key, required this.engine, required super.child});

  final KamraEngine engine;

  static KamraEngine of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KamraScope>()!.engine;

  @override
  bool updateShouldNotify(KamraScope oldWidget) => engine != oldWidget.engine;
}
