// Segment-display lettering drawn in code.
//
// Numerals use the classic seven segments; letters borrow seven more (the
// diagonals and centre bars of a 14-segment display) so words stay readable.
// Every segment is a small polygon defined once in a unit cell. A font builds
// one Path per glyph at a given height and reuses it, and unlit "ghost"
// segments are drawn faintly behind, as on a camera's top LCD.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

abstract final class Lcd {
  /// Proportions of one cell, as fractions of its height.
  static const double cellWidth = 0.6;
  static const double thickness = 0.11;
  static const double slant = 0.09;
  static const double advance = 0.83;
  static const double narrowAdvance = 0.30;

  // Segment bits. a-g are the classic seven (g is split in two halves).
  static const int a = 1 << 0, b = 1 << 1, c = 1 << 2, d = 1 << 3;
  static const int e = 1 << 4, f = 1 << 5, g1 = 1 << 6, g2 = 1 << 7;
  // Upper diagonals and centre bar, then the lower ones.
  static const int h = 1 << 8, i = 1 << 9, j = 1 << 10;
  static const int k = 1 << 11, l = 1 << 12, m = 1 << 13;
  // Punctuation shapes that are not part of the cell.
  static const int dot = 1 << 14, colonTop = 1 << 15, colonBottom = 1 << 16;

  static const int g = g1 | g2;
  static const int seven = a | b | c | d | e | f | g;
  static const int fourteen = seven | h | i | j | k | l | m;
  static const int shapeCount = 17;

  /// The degree sign, which is outside ASCII.
  static const int degree = 0xB0;

  /// One polygon per bit (x, y pairs), in a cell of height 1, slant applied.
  static final List<Float32List> polygons = _buildPolygons();

  static final Uint32List _ascii = _buildTable();

  /// Which segments are lit for a character. Unknown characters are blank.
  static int maskOf(int codeUnit) {
    if (codeUnit < 128) return _ascii[codeUnit];
    return codeUnit == degree ? a | b | f | g : 0;
  }

  /// How far the pen moves after a character, as a fraction of the height.
  static double advanceOf(int codeUnit) =>
      codeUnit == 0x2E || codeUnit == 0x3A ? narrowAdvance : advance;

  static Uint32List _buildTable() {
    final t = Uint32List(128);
    const glyphs = <String, int>{
      '0': a | b | c | d | e | f,
      '1': b | c,
      '2': a | b | d | e | g,
      '3': a | b | c | d | g,
      '4': b | c | f | g,
      '5': a | c | d | f | g,
      '6': a | c | d | e | f | g,
      '7': a | b | c,
      '8': seven,
      '9': a | b | c | d | f | g,
      'A': a | b | c | e | f | g,
      'B': a | b | c | d | g2 | i | l,
      'C': a | d | e | f,
      'D': a | b | c | d | i | l,
      'E': a | d | e | f | g,
      'F': a | e | f | g,
      'G': a | c | d | e | f | g2,
      'H': b | c | e | f | g,
      'I': a | d | i | l,
      'J': b | c | d | e,
      'K': e | f | g1 | j | m,
      'L': d | e | f,
      'M': b | c | e | f | h | j,
      'N': b | c | e | f | h | m,
      'O': a | b | c | d | e | f,
      'P': a | b | e | f | g,
      'Q': a | b | c | d | e | f | m,
      'R': a | b | e | f | g | m,
      'S': a | c | d | f | g,
      'T': a | i | l,
      'U': b | c | d | e | f,
      'V': e | f | j | k,
      'W': b | c | e | f | k | m,
      'X': h | j | k | m,
      'Y': h | j | l,
      'Z': a | d | j | k,
      '-': g,
      '+': g | i | l,
      '/': j | k,
      '_': d,
      '=': g | d,
      '.': dot,
      ':': colonTop | colonBottom,
    };
    glyphs.forEach((char, mask) {
      t[char.codeUnitAt(0)] = mask;
      final lower = char.toLowerCase().codeUnitAt(0);
      if (lower != char.codeUnitAt(0)) t[lower] = mask;
    });
    // The f of "f/1.4": an F without the right half of its middle bar.
    t[0x66] = a | e | f | g1;
    return t;
  }

  static List<Float32List> _buildPolygons() {
    const t = thickness, w = cellWidth, gap = 0.02;
    const xl = t / 2, xr = w - t / 2, xc = w / 2;
    const yt = t / 2, ym = 0.5, yb = 1 - t / 2;

    Float32List sheared(List<double> p) {
      final out = Float32List(p.length);
      for (var n = 0; n < p.length; n += 2) {
        out[n] = p[n] + (1 - p[n + 1]) * slant;
        out[n + 1] = p[n + 1];
      }
      return out;
    }

    // A bar with pointed ends between two points on its centre line.
    Float32List bar(
      double x0,
      double y0,
      double x1,
      double y1, [
      double th = t,
    ]) {
      final dx = x1 - x0, dy = y1 - y0;
      final len = math.sqrt(dx * dx + dy * dy);
      final ux = dx / len, uy = dy / len;
      final nx = -uy * th / 2, ny = ux * th / 2;
      final tip = th / 2;
      return sheared([
        x0, y0, //
        x0 + ux * tip + nx, y0 + uy * tip + ny,
        x1 - ux * tip + nx, y1 - uy * tip + ny,
        x1, y1,
        x1 - ux * tip - nx, y1 - uy * tip - ny,
        x0 + ux * tip - nx, y0 + uy * tip - ny,
      ]);
    }

    Float32List square(double cx, double cy, double s) => sheared([
      cx - s / 2, cy - s / 2, //
      cx + s / 2, cy - s / 2,
      cx + s / 2, cy + s / 2,
      cx - s / 2, cy + s / 2,
    ]);

    // The diagonals run from just inside a corner to just beside the
    // centre: (dx, dy) below are how far each end stays clear.
    const thin = t * 0.7, cx = t * 0.72, cy = t * 0.68;
    const mx = t * 0.5, my = t * 0.62;
    return [
      bar(xl + gap, yt, xr - gap, yt), // a
      bar(xr, yt + gap, xr, ym - gap), // b
      bar(xr, ym + gap, xr, yb - gap), // c
      bar(xl + gap, yb, xr - gap, yb), // d
      bar(xl, ym + gap, xl, yb - gap), // e
      bar(xl, yt + gap, xl, ym - gap), // f
      bar(xl + gap, ym, xc - gap / 2, ym), // g1
      bar(xc + gap / 2, ym, xr - gap, ym), // g2
      bar(xl + cx, yt + cy, xc - mx, ym - my, thin), // h
      bar(xc, yt + cy, xc, ym - gap, thin), // i
      bar(xr - cx, yt + cy, xc + mx, ym - my, thin), // j
      bar(xc - mx, ym + my, xl + cx, yb - cy, thin), // k
      bar(xc, ym + gap, xc, yb - cy, thin), // l
      bar(xc + mx, ym + my, xr - cx, yb - cy, thin), // m
      square(t * 0.75, yb, t), // dot
      square(t * 0.75, 0.33, t), // colon, top
      square(t * 0.75, 0.67, t), // colon, bottom
    ];
  }
}

/// A fixed-size line of characters that can be refilled every frame without
/// allocating: numbers are written digit by digit, never through a String.
class LcdBuffer {
  LcdBuffer(int capacity) : codes = Uint16List(capacity);

  LcdBuffer.text(String text) : codes = Uint16List(text.length) {
    addText(text);
  }

  final Uint16List codes;
  int length = 0;

  void clear() => length = 0;

  void add(int codeUnit) {
    if (length < codes.length) codes[length++] = codeUnit;
  }

  void addText(String text) {
    for (var n = 0; n < text.length; n++) {
      add(text.codeUnitAt(n));
    }
  }

  /// Writes a non-negative integer, padded with zeros to [minDigits].
  void addInt(int value, {int minDigits = 1}) {
    if (value < 0) {
      add(0x2D);
      value = -value;
    }
    var digits = 1;
    var limit = 10;
    while (value >= limit && digits < 18) {
      limit *= 10;
      digits++;
    }
    if (digits < minDigits) digits = minDigits;
    var divisor = 1;
    for (var n = 1; n < digits; n++) {
      divisor *= 10;
    }
    for (var n = 0; n < digits; n++) {
      add(0x30 + (value ~/ divisor) % 10);
      divisor ~/= 10;
    }
  }

  /// Writes a number with a fixed count of [decimals], e.g. 1.4 or 03.2.
  void addFixed(double value, {int decimals = 1, int minIntDigits = 1}) {
    var scale = 1;
    for (var n = 0; n < decimals; n++) {
      scale *= 10;
    }
    final scaled = (value.abs() * scale).round();
    if (value < 0 && scaled != 0) add(0x2D);
    addInt(scaled ~/ scale, minDigits: minIntDigits);
    if (decimals > 0) {
      add(0x2E);
      addInt(scaled % scale, minDigits: decimals);
    }
  }
}

/// The glyph paths at one size. Get one with [LcdFont.of]; they are shared.
class LcdFont {
  LcdFont._(this.height) {
    final scale = Float64List(16)
      ..[0] = height
      ..[5] = height
      ..[10] = 1
      ..[15] = 1;
    for (final polygon in Lcd.polygons) {
      final points = [
        for (var n = 0; n < polygon.length; n += 2)
          Offset(polygon[n], polygon[n + 1]),
      ];
      _shapes.add((Path()..addPolygon(points, true)).transform(scale));
    }
    ghostSeven = _combine(Lcd.seven);
    ghostFourteen = _combine(Lcd.fourteen);
    // Build every glyph now so that painting never has to.
    for (var code = 0; code < 128; code++) {
      _path(Lcd.maskOf(code));
    }
    _path(Lcd.maskOf(Lcd.degree));
  }

  static final Map<int, LcdFont> _fonts = {};

  /// The font for glyphs [height] logical pixels tall.
  static LcdFont of(double height) =>
      _fonts[(height * 4).round()] ??= LcdFont._((height * 4).round() / 4);

  final double height;
  final List<Path> _shapes = [];
  final Map<int, Path> _glyphs = {};
  late final Path ghostSeven, ghostFourteen;

  Path _combine(int mask) {
    final path = Path();
    for (var bit = 0; bit < Lcd.shapeCount; bit++) {
      if (mask & (1 << bit) != 0) path.addPath(_shapes[bit], Offset.zero);
    }
    return path;
  }

  Path _path(int mask) => _glyphs[mask] ??= _combine(mask);

  /// The cached path of the lit segments of a character.
  Path glyph(int codeUnit) => _path(Lcd.maskOf(codeUnit));

  /// Width of [text] at this size.
  double measure(LcdBuffer text) {
    var w = 0.0;
    for (var n = 0; n < text.length; n++) {
      w += Lcd.advanceOf(text.codes[n]);
    }
    // The last cell does not need its trailing gap.
    return (w - (Lcd.advance - Lcd.cellWidth - Lcd.slant)) * height;
  }

  /// Draws [text] with its top-left corner at ([x], [y]). With [ghost], the
  /// unlit segments of every cell that holds a character are drawn first;
  /// [letters] selects the 14-segment ghost instead of the 7-segment one.
  void paint(
    Canvas canvas,
    double x,
    double y,
    LcdBuffer text,
    Paint lit, {
    Paint? ghost,
    bool letters = false,
  }) {
    canvas.save();
    canvas.translate(x, y);
    for (var n = 0; n < text.length; n++) {
      final code = text.codes[n];
      final step = Lcd.advanceOf(code) * height;
      // Blank cells and punctuation stay dark: ghosts only behind glyphs.
      if (ghost != null && code != 0x20 && step > Lcd.narrowAdvance * height) {
        canvas.drawPath(letters ? ghostFourteen : ghostSeven, ghost);
      }
      final mask = Lcd.maskOf(code);
      if (mask != 0) canvas.drawPath(_path(mask), lit);
      canvas.translate(step, 0);
    }
    canvas.restore();
  }
}
