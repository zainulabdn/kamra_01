import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/lcd.dart';
import 'package:kamra_01/store/roll.dart';
import 'package:kamra_01/store/shot.dart';

void main() {
  test('the starting settings expose the street correctly', () {
    final f = LiveFrame();
    expect(Exposure.error(f.fNumber, f.shutter, f.iso).abs(), lessThan(0.2));
  });

  test('each dial moves the exposure by a stop per stop', () {
    final base = Exposure.error(2.8, 1 / 30, 3200);
    expect(Exposure.error(2.8, 1 / 15, 3200) - base, closeTo(1, 0.01));
    expect(Exposure.error(2.8, 1 / 30, 6400) - base, closeTo(1, 0.01));
    expect(Exposure.error(4, 1 / 30, 3200) - base, closeTo(-1, 0.03));
    // The exposure triangle: open up two stops, shorten the shutter two.
    // (Marked stops are rounded: f/1.4 is not quite 2 x f/2.8, nor 1/125
    // quite 4 x 1/30.)
    expect(Exposure.error(1.4, 1 / 125, 3200), closeTo(base, 0.1));
  });

  test('a lens cannot open wider than it is built for', () {
    for (var i = 0; i < kLenses.length; i++) {
      final stops = Exposure.aperturesFor(i);
      expect(stops.first, kLenses[i].fNumber);
      expect(stops.last, 16);
    }
  });

  test('settings are written the way a camera shows them', () {
    String write(void Function(LcdBuffer b) fill) {
      final b = LcdBuffer(12);
      fill(b);
      return String.fromCharCodes(b.codes.sublist(0, b.length));
    }

    expect(write((b) => Exposure.writeAperture(b, 2.8)), 'F2.8');
    expect(write((b) => Exposure.writeAperture(b, 16)), 'F16');
    expect(write((b) => Exposure.writeAperture(b, 2)), 'F2');
    expect(write((b) => Exposure.writeShutter(b, 1 / 125)), '1/125');
    expect(write((b) => Exposure.writeShutter(b, 1)), '1S');
  });

  test('a roll holds 36 frames, numbered, and can be reloaded', () {
    final roll = Roll();
    const s = ShotSettings(
      lens: 1,
      fNumber: 2.8,
      shutter: 1 / 30,
      iso: 3200,
      focus: 4,
    );
    for (var i = 0; i < Roll.length; i++) {
      expect(roll.take(s)!.frame, i + 1);
    }
    expect(roll.full, isTrue);
    expect(roll.take(s), isNull);
    roll.reload();
    expect(roll.count, 0);
  });

  test('a photo keeps the settings it was taken with', () {
    final live = LiveFrame()
      ..fNumber = 1.4
      ..focus = 1.3
      ..panX = 0.1
      ..time = 7;
    final photo = ShotSettings.of(live);
    live
      ..fNumber = 8
      ..focus = 40;
    expect(photo.fNumber, 1.4);
    expect(photo.focus, 1.3);
    expect(photo.panX, 0.1);
    expect(photo.time, 7);
  });
}
