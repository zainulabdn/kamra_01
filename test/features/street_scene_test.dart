import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/features/shoot/street_scene.dart';

void main() {
  const base = ShotSettings(
    lens: 1,
    fNumber: 2.8,
    shutter: 1 / 30,
    iso: 3200,
    focus: 4,
    time: 3,
  );

  test('a light at the focus distance is sharp, and blurs either side', () {
    const w = 400.0;
    final atFocus = StreetPainter.radiusAt(base, 4, w);
    expect(atFocus, closeTo(StreetPainter.sharp, 1e-9));
    expect(StreetPainter.radiusAt(base, 2, w), greaterThan(atFocus));
    expect(StreetPainter.radiusAt(base, 40, w), greaterThan(atFocus));
    // Wider aperture, more blur; longer lens, more blur.
    final wide = ShotSettings.of(base).copyWithForTest(fNumber: 1.4);
    expect(
      StreetPainter.radiusAt(wide, 40, w),
      greaterThan(StreetPainter.radiusAt(base, 40, w)),
    );
    final long = ShotSettings.of(base).copyWithForTest(lens: 2);
    expect(
      StreetPainter.radiusAt(long, 40, w),
      greaterThan(StreetPainter.radiusAt(base, 40, w)),
    );
  });

  test('tap-to-focus finds the distance of the light under the finger', () {
    final scene = StreetScene();
    const rect = Rect.fromLTWH(0, 0, 300, 450);
    // Find where a known light lands, then tap exactly there.
    final out = Float32List(2);
    StreetPainter.project(base, rect, -3.1, 3.3, 10, out, 0);
    final depth = scene.depthNear(base, rect, Offset(out[0], out[1]));
    expect(depth, isNotNull);
    expect(depth, 10, reason: 'the neon sign is ten metres away');
    expect(
      scene.depthNear(base, rect, const Offset(-500, -500)),
      isNull,
      reason: 'nothing there',
    );
  });

  Future<double> brightness(WidgetTester tester, ShotSettings s) async {
    late double mean;
    await tester.runAsync(() async {
      final painter = StreetPainter(StreetScene());
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), const Rect.fromLTWH(0, 0, 120, 180), s);
      final image = await recorder.endRecording().toImage(120, 180);
      final data = (await image.toByteData())!;
      var sum = 0;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        sum += data.getUint8(i) + data.getUint8(i + 1) + data.getUint8(i + 2);
      }
      mean = sum / (data.lengthInBytes / 4) / 3;
    });
    return mean;
  }

  testWidgets('more exposure, brighter frame', (tester) async {
    final dark = await brightness(
      tester,
      ShotSettings.of(base).copyWithForTest(iso: 400),
    );
    final normal = await brightness(tester, base);
    final bright = await brightness(
      tester,
      ShotSettings.of(base).copyWithForTest(shutter: 1 / 4),
    );
    expect(dark, lessThan(normal));
    expect(normal, lessThan(bright));
  });

  testWidgets('the same settings draw the same frame', (tester) async {
    expect(await brightness(tester, base), await brightness(tester, base));
  });
}

extension on ShotSettings {
  ShotSettings copyWithForTest({
    int? lens,
    double? fNumber,
    double? shutter,
    int? iso,
  }) => ShotSettings(
    lens: lens ?? this.lens,
    fNumber: fNumber ?? this.fNumber,
    shutter: shutter ?? this.shutter,
    iso: iso ?? this.iso,
    focus: focus,
    panX: panX,
    panY: panY,
    look: look,
    time: time,
    seed: seed,
  );
}
