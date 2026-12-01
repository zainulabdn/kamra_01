import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/lcd.dart';

int _bits(int mask) {
  var n = 0;
  for (var b = 0; b < Lcd.shapeCount; b++) {
    if (mask & (1 << b) != 0) n++;
  }
  return n;
}

String _read(LcdBuffer b) => String.fromCharCodes(b.codes.sublist(0, b.length));

void main() {
  group('glyphs', () {
    test('numerals are the classic seven-segment shapes', () {
      // Lit segments per digit on a seven-segment display, counting the
      // middle bar as one.
      const lit = [6, 2, 5, 5, 4, 5, 6, 3, 7, 6];
      for (var d = 0; d < 10; d++) {
        final mask = Lcd.maskOf(0x30 + d);
        expect(mask & ~Lcd.seven, 0, reason: '$d uses only the 7 segments');
        final middle = mask & Lcd.g;
        expect(middle == 0 || middle == Lcd.g, isTrue, reason: '$d');
        expect(_bits(mask) - (middle == 0 ? 0 : 1), lit[d], reason: '$d');
      }
      expect(Lcd.maskOf(0x38), Lcd.seven);
      expect(Lcd.maskOf(0x31), Lcd.b | Lcd.c);
    });

    test('every letter and label symbol has a shape, and they differ', () {
      const needed = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/.:-f';
      final seen = <int, String>{};
      for (final ch in needed.split('')) {
        final mask = Lcd.maskOf(ch.codeUnitAt(0));
        expect(mask, isNot(0), reason: ch);
        // O and 0, S and 5, Z... share shapes on real displays too; only
        // letters must be told apart from other letters.
        if (RegExp('[A-Z]').hasMatch(ch)) {
          expect(
            seen.containsKey(mask),
            isFalse,
            reason: '$ch looks like ${seen[mask]}',
          );
          seen[mask] = ch;
        }
      }
      expect(Lcd.maskOf(Lcd.degree), isNot(0));
      expect(Lcd.maskOf('a'.codeUnitAt(0)), Lcd.maskOf('A'.codeUnitAt(0)));
      expect(Lcd.maskOf(' '.codeUnitAt(0)), 0);
      // "f" for f-stops is not a capital F.
      expect(
        Lcd.maskOf('f'.codeUnitAt(0)),
        isNot(Lcd.maskOf('F'.codeUnitAt(0))),
      );
    });

    test('segment polygons stay inside the cell', () {
      expect(Lcd.polygons.length, Lcd.shapeCount);
      for (final poly in Lcd.polygons) {
        expect(poly.length, greaterThanOrEqualTo(8));
        for (var n = 0; n < poly.length; n += 2) {
          expect(poly[n], inInclusiveRange(-1e-6, Lcd.cellWidth + Lcd.slant));
          expect(poly[n + 1], inInclusiveRange(-1e-6, 1 + 1e-6));
        }
      }
    });
  });

  group('LcdBuffer', () {
    test('writes integers digit by digit', () {
      final b = LcdBuffer(8);
      b.addInt(0);
      expect(_read(b), '0');
      b
        ..clear()
        ..addInt(45, minDigits: 3);
      expect(_read(b), '045');
      b
        ..clear()
        ..addInt(9550);
      expect(_read(b), '9550');
      b
        ..clear()
        ..addInt(1000, minDigits: 2);
      expect(_read(b), '1000');
      b
        ..clear()
        ..addInt(-7, minDigits: 2);
      expect(_read(b), '-07');
    });

    test('writes fixed decimals with correct rounding', () {
      final b = LcdBuffer(8);
      b.addFixed(1.4);
      expect(_read(b), '1.4');
      b
        ..clear()
        ..addFixed(2.96);
      expect(_read(b), '3.0');
      b
        ..clear()
        ..addFixed(3.2, minIntDigits: 2);
      expect(_read(b), '03.2');
      b
        ..clear()
        ..addFixed(16, decimals: 0);
      expect(_read(b), '16');
      b
        ..clear()
        ..addFixed(0.049, decimals: 2);
      expect(_read(b), '0.05');
    });

    test('never writes past its capacity', () {
      final b = LcdBuffer(3)..addText('KAMRA');
      expect(_read(b), 'KAM');
    });
  });

  group('LcdFont', () {
    test('is shared per size and reuses glyph paths', () {
      final font = LcdFont.of(20);
      expect(identical(LcdFont.of(20), font), isTrue);
      expect(identical(font.glyph(0x38), font.glyph(0x38)), isTrue);
      // 8, B-less: the same segments give the same cached path.
      expect(identical(font.glyph(0x4F), font.glyph(0x30)), isTrue);
      expect(identical(LcdFont.of(24), font), isFalse);
    });

    test('glyph paths scale with the font height', () {
      final small = LcdFont.of(10).glyph(0x38).getBounds();
      final big = LcdFont.of(40).glyph(0x38).getBounds();
      expect(small.height, closeTo(10, 0.01));
      expect(big.height, closeTo(40, 0.01));
      expect(big.width / small.width, closeTo(4, 0.01));
    });

    test('measures text and paints it without throwing', () {
      final font = LcdFont.of(20);
      final text = LcdBuffer.text('045');
      final one = font.measure(LcdBuffer.text('0'));
      expect(one, closeTo(20 * (Lcd.cellWidth + Lcd.slant), 1e-6));
      expect(font.measure(text), closeTo(one + 2 * 20 * Lcd.advance, 1e-6));
      // A decimal point is a narrow glyph.
      expect(
        font.measure(LcdBuffer.text('1.4')),
        lessThan(font.measure(LcdBuffer.text('104'))),
      );
      final recorder = PictureRecorder();
      font.paint(
        Canvas(recorder),
        4,
        4,
        text,
        Paint(),
        ghost: Paint(),
        letters: true,
      );
      recorder.endRecording().dispose();
    });
  });
}
