import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Makes the test screen the size of a phone held upright (402 x 874 logical
/// pixels at 3x), instead of the 800 x 600 landscape default. Layouts here
/// are designed for portrait only.
void usePhoneScreen(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1206, 2622)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}
