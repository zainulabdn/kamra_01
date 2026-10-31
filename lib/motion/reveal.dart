// Words and blocks that arrive, figures that roll, buttons that give.
//
// Every effect here animates by painting, never by rebuilding. Each one is a
// render object that reads a progress (0 = not there yet, 1 = settled) while
// it paints, and repaints when that changes. The real Text stays in the tree
// the whole time, laid out where it will end up, so screen readers, hit
// testing and the tests see the final words from the first frame: only the
// pixels arrive. At 1 the child paints itself as usual and the effect costs
// nothing.
//
// A progress can come from anything: a route's animation, the Home pager (so
// the words follow your finger), a scrub, or the clock in [OnSight], which
// starts the first time a widget is on screen.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app/tokens.dart';

/// Curves and timings shared by everything that arrives, so the whole app
/// moves as one.
abstract final class Motion {
  /// A quick start and a long, soft landing (an exponential ease-out).
  static const Curve land = Cubic(0.16, 1, 0.3, 1);

  /// A headline rising into place.
  static const Duration line = Duration(milliseconds: 760);

  /// A label typing itself out.
  static const Duration decode = Duration(milliseconds: 620);

  /// A block rising and fading in.
  static const Duration block = Duration(milliseconds: 680);

  /// The gap between things that arrive one after another.
  static const Duration step = Duration(milliseconds: 70);
}

/// [t] rescaled so that [from] reads 0 and [to] reads 1, clamped to 0..1.
double span(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// A progress worked out from other values each time it is read, for
/// effects that follow more than one thing (the Home pager and the intro).
/// It stores nothing: listeners are handed straight to [source].
class Derived implements ValueListenable<double> {
  Derived(this.source, this.compute);

  final Listenable source;
  final double Function() compute;

  @override
  double get value => compute();

  @override
  void addListener(VoidCallback listener) => source.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => source.removeListener(listener);
}

/// How pages arrive: fading in while rising a short way, and leaving the
/// same way in reverse. With reduced motion they only fade.
Widget riseTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) => FadeTransition(
  opacity: animation,
  child: SlideTransition(
    position: MediaQuery.disableAnimationsOf(context)
        ? const AlwaysStoppedAnimation(Offset.zero)
        : animation.drive(_riseTween),
    child: child,
  ),
);

final Animatable<Offset> _riseTween = Tween(
  begin: const Offset(0, 0.04),
  end: Offset.zero,
).chain(CurveTween(curve: Motion.land));

// ---------------------------------------------------------------------------
// Render objects

/// A proxy that repaints whenever its progress changes.
abstract class _RenderFollow extends RenderProxyBox {
  _RenderFollow(this._progress);

  ValueListenable<double> _progress;

  set progress(ValueListenable<double> value) {
    if (identical(value, _progress)) return;
    if (attached) _progress.removeListener(changed);
    _progress = value;
    if (attached) _progress.addListener(changed);
    changed();
  }

  double get t => _progress.value;

  void changed() => markNeedsPaint();

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _progress.addListener(changed);
  }

  @override
  void detach() {
    _progress.removeListener(changed);
    super.detach();
  }
}

RenderParagraph? _paragraphIn(RenderObject? node) {
  if (node == null) return null;
  if (node is RenderParagraph) return node;
  RenderParagraph? found;
  node.visitChildren((child) => found ??= _paragraphIn(child));
  return found;
}

/// The plain text and its style, if [p] holds one run of plain text.
(String, TextStyle)? _plain(RenderParagraph p) {
  final span = p.text;
  if (span is! TextSpan || (span.children?.isNotEmpty ?? false)) return null;
  final style = span.style;
  if (style == null) return null;
  return (span.text ?? '', style);
}

/// A TextPainter laid out exactly as [p] lays out its text.
TextPainter _mirror(RenderParagraph p) {
  final c = p.constraints;
  final wraps = p.softWrap || p.overflow == TextOverflow.ellipsis;
  return TextPainter(
    text: p.text,
    textAlign: p.textAlign,
    textDirection: p.textDirection,
    textScaler: p.textScaler,
    maxLines: p.maxLines,
    ellipsis: p.overflow == TextOverflow.ellipsis ? '…' : null,
    locale: p.locale,
    strutStyle: p.strutStyle,
    textWidthBasis: p.textWidthBasis,
    textHeightBehavior: p.textHeightBehavior,
  )..layout(
    minWidth: c.minWidth,
    maxWidth: wraps ? c.maxWidth : double.infinity,
  );
}

Offset _originOf(RenderBox box, RenderObject ancestor) =>
    MatrixUtils.transformPoint(box.getTransformTo(ancestor), Offset.zero);

/// Single characters of one monospaced style, laid out once and shared by
/// every effect that draws that style a character at a time.
class _Glyphs {
  _Glyphs._(this.style, this.scaler) {
    final one = _lay('0'), two = _lay('00');
    advance = two.width - one.width;
    one.dispose();
    two.dispose();
  }

  static final Map<(TextStyle, TextScaler), _Glyphs> _cache = {};

  static _Glyphs of(TextStyle style, TextScaler scaler) =>
      _cache.putIfAbsent((style, scaler), () => _Glyphs._(style, scaler));

  final TextStyle style;
  final TextScaler scaler;

  /// From one character to the next.
  late final double advance;

  final Map<int, TextPainter> _chars = {};

  TextPainter _lay(String s) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  TextPainter operator [](int codeUnit) =>
      _chars[codeUnit] ??= _lay(String.fromCharCode(codeUnit));
}

// --- Lines rising through slots --------------------------------------------

/// Text that rises into place a line at a time, each line coming up from
/// behind its own edge like type through a slot. [child] must be a Text.
class LineReveal extends SingleChildRenderObjectWidget {
  const LineReveal({
    super.key,
    required this.progress,
    this.stagger = 0.16,
    required Widget super.child,
  });

  final ValueListenable<double> progress;

  /// How long after the line above each line starts, as a share of the time
  /// one line takes.
  final double stagger;

  @override
  RenderLineReveal createRenderObject(BuildContext context) =>
      RenderLineReveal(progress, stagger);

  @override
  void updateRenderObject(BuildContext context, RenderLineReveal renderObject) {
    renderObject
      ..progress = progress
      ..stagger = stagger;
  }
}

class _Line {
  _Line(this.painter, this.at, this.slot);

  final TextPainter painter;

  /// Where the line is painted once it has arrived, and the slot it rises
  /// through, both relative to the paragraph.
  final Offset at;
  final Rect slot;
}

class RenderLineReveal extends _RenderFollow {
  RenderLineReveal(super.progress, this._stagger);

  double _stagger;
  set stagger(double value) {
    if (value == _stagger) return;
    _stagger = value;
    markNeedsPaint();
  }

  List<_Line>? _lines;
  Offset _origin = Offset.zero;
  bool _stale = true;

  /// How many lines the text was split into.
  @visibleForTesting
  int get lineCount {
    _split();
    return _lines?.length ?? 0;
  }

  @override
  void performLayout() {
    super.performLayout();
    _stale = true;
  }

  @override
  void detach() {
    _drop();
    super.detach();
  }

  void _drop() {
    for (final line in _lines ?? const <_Line>[]) {
      line.painter.dispose();
    }
    _lines = null;
    _stale = true;
  }

  // Splits the text into lines broken exactly where the Text breaks them,
  // each with its own painter, so one line can move without its neighbours.
  // Done once per layout, and only when the text actually has to move.
  void _split() {
    if (!_stale) return;
    _drop();
    _stale = false;
    final p = _paragraphIn(child);
    if (p == null || !p.hasSize) return;
    final plain = _plain(p);
    if (plain == null) return;
    final (text, style) = plain;
    final layout = _mirror(p);
    if (layout.didExceedMaxLines) {
      layout.dispose();
      return;
    }
    _origin = _originOf(p, this);
    final metrics = layout.computeLineMetrics();
    final starts = [
      for (final m in metrics)
        layout
            .getPositionForOffset(
              Offset(m.left + 0.5, m.baseline - m.ascent / 2),
            )
            .offset,
    ];
    final lines = <_Line>[];
    for (var i = 0; i < metrics.length; i++) {
      final m = metrics[i];
      final end = i + 1 < metrics.length ? starts[i + 1] : text.length;
      if (starts[i] < 0 || end > text.length || end <= starts[i]) continue;
      final words = text.substring(starts[i], end).trimRight();
      if (words.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: words, style: style),
        textDirection: p.textDirection,
        textScaler: p.textScaler,
        locale: p.locale,
        strutStyle: p.strutStyle,
        textHeightBehavior: p.textHeightBehavior,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      // The slot is a little taller than the line, so accents and tails
      // are not clipped once the line is home.
      final pad = (m.ascent + m.descent) * 0.18;
      lines.add(
        _Line(
          painter,
          Offset(m.left, m.baseline - baseline),
          Rect.fromLTRB(
            -2 * pad,
            m.baseline - m.ascent - pad,
            p.size.width + 2 * pad,
            m.baseline + m.descent + pad,
          ),
        ),
      );
    }
    layout.dispose();
    _lines = lines;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final v = t;
    if (v >= 1) {
      context.paintChild(child, offset);
      return;
    }
    if (v <= 0) return;
    _split();
    final lines = _lines;
    if (lines == null) {
      // Not one plain run of text, or cut short: rise as a single block.
      final drop = (1 - Motion.land.transform(v)) * size.height;
      context.pushClipRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        (context, offset) =>
            context.paintChild(child, offset.translate(0, drop)),
      );
      return;
    }
    final canvas = context.canvas;
    final total = 1 + _stagger * (lines.length - 1);
    final origin = offset + _origin;
    for (var i = 0; i < lines.length; i++) {
      final local = v * total - i * _stagger;
      if (local <= 0) break;
      final line = lines[i];
      if (local >= 1) {
        line.painter.paint(canvas, origin + line.at);
        continue;
      }
      final slot = line.slot.shift(origin);
      final drop = (1 - Motion.land.transform(local)) * slot.height;
      canvas
        ..save()
        ..clipRect(slot);
      line.painter.paint(canvas, origin + line.at.translate(0, drop));
      canvas.restore();
    }
  }
}

// --- Labels that type themselves out ---------------------------------------

/// One line of monospaced text that types itself out: a short run of random
/// characters races ahead, and each one locks onto the real letter behind
/// it, like a readout finding its value. [child] must be a Text in a
/// monospaced font.
class Decode extends SingleChildRenderObjectWidget {
  const Decode({
    super.key,
    required this.progress,
    this.color = KColors.amber,
    required Widget super.child,
  });

  final ValueListenable<double> progress;

  /// Colour of the racing characters.
  final Color color;

  @override
  RenderDecode createRenderObject(BuildContext context) =>
      RenderDecode(progress, color);

  @override
  void updateRenderObject(BuildContext context, RenderDecode renderObject) {
    renderObject
      ..progress = progress
      ..color = color;
  }
}

class RenderDecode extends _RenderFollow {
  RenderDecode(super.progress, this._color);

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    _stale = true;
    markNeedsPaint();
  }

  static const String _alphabet = 'ABCDEFGHKLMNPRSTUVXYZ0123456789#/+';

  /// Racing characters ahead of the settled ones.
  static const int _run = 4;

  String _text = '';
  Offset _origin = Offset.zero;
  _Glyphs? _glyphs;
  bool _stale = true;

  @override
  void performLayout() {
    super.performLayout();
    _stale = true;
  }

  void _measure() {
    if (!_stale) return;
    _stale = false;
    _glyphs = null;
    final p = _paragraphIn(child);
    if (p == null || !p.hasSize) return;
    final plain = _plain(p);
    if (plain == null) return;
    final layout = _mirror(p);
    final lines = layout.computeLineMetrics();
    layout.dispose();
    if (lines.length != 1) return;
    _text = plain.$1;
    _origin = _originOf(p, this) + Offset(lines.first.left, 0);
    _glyphs = _Glyphs.of(plain.$2.copyWith(color: _color), p.textScaler);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final v = t;
    if (v >= 1) {
      context.paintChild(child, offset);
      return;
    }
    if (v <= 0) return;
    _measure();
    final glyphs = _glyphs;
    if (glyphs == null) {
      // Not a single line: wipe it on from the left instead.
      context.pushClipRect(
        needsCompositing,
        offset,
        Rect.fromLTWH(0, 0, size.width * v, size.height),
        (context, offset) => context.paintChild(child, offset),
      );
      return;
    }
    final n = _text.length;
    final head = v * (n + _run);
    final settled = math.min(math.max((head - _run).floor(), 0), n);
    final shown = math.min(math.max(head.floor(), 0), n);
    if (settled > 0) {
      context.pushClipRect(
        needsCompositing,
        offset,
        Rect.fromLTRB(
          -8,
          -8,
          _origin.dx + settled * glyphs.advance,
          size.height + 8,
        ),
        (context, offset) => context.paintChild(child, offset),
      );
    }
    final canvas = context.canvas;
    final tick = (v * 40).floor();
    final origin = offset + _origin;
    for (var k = settled; k < shown; k++) {
      if (_text.codeUnitAt(k) == 0x20) continue;
      final pick = (k * 7 + tick * 13 + k * tick) % _alphabet.length;
      glyphs[_alphabet.codeUnitAt(pick)].paint(
        canvas,
        origin.translate(k * glyphs.advance, 0),
      );
    }
  }
}

// --- Figures that roll -----------------------------------------------------

/// Text that rolls to its new value like an odometer whenever it changes:
/// each character that differs turns over in its own column, the right-hand
/// columns first, upwards for a larger number and downwards for a smaller
/// one. For one line in a monospaced font.
class RollText extends StatefulWidget {
  const RollText(
    this.text, {
    super.key,
    required this.style,
    this.textKey,
    this.textAlign,
    this.overflow,
    this.duration = const Duration(milliseconds: 620),
  });

  final String text;
  final TextStyle style;

  /// Key for the Text inside (tests read the value from it).
  final Key? textKey;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final Duration duration;

  @override
  State<RollText> createState() => _RollTextState();
}

class _RollTextState extends State<RollText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  String _from = '';
  bool _up = true;

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  static double _digits(String s) {
    var n = 0.0;
    for (final c in s.codeUnits) {
      if (c >= 0x30 && c <= 0x39) n = n * 10 + (c - 0x30);
    }
    return n;
  }

  @override
  void didUpdateWidget(RollText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _from = old.text;
    _up = _digits(widget.text) >= _digits(old.text);
    if (MediaQuery.disableAnimationsOf(context)) {
      _roll.value = 1;
    } else {
      _roll.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) => _Roll(
    progress: _roll,
    from: _from,
    to: widget.text,
    up: _up,
    child: Text(
      widget.text,
      key: widget.textKey,
      style: widget.style,
      textAlign: widget.textAlign,
      overflow: widget.overflow,
      maxLines: 1,
    ),
  );
}

class _Roll extends SingleChildRenderObjectWidget {
  const _Roll({
    required this.progress,
    required this.from,
    required this.to,
    required this.up,
    required Widget super.child,
  });

  final ValueListenable<double> progress;
  final String from, to;
  final bool up;

  @override
  _RenderRoll createRenderObject(BuildContext context) =>
      _RenderRoll(progress, from, to, up);

  @override
  void updateRenderObject(BuildContext context, _RenderRoll renderObject) {
    renderObject
      ..progress = progress
      ..from = from
      ..to = to
      ..up = up;
  }
}

class _RenderRoll extends _RenderFollow {
  _RenderRoll(super.progress, this._from, this._to, this._up);

  String _from, _to;
  bool _up;

  set from(String value) {
    if (value == _from) return;
    _from = value;
    markNeedsPaint();
  }

  set to(String value) {
    if (value == _to) return;
    _to = value;
    markNeedsPaint();
  }

  set up(bool value) {
    if (value == _up) return;
    _up = value;
    markNeedsPaint();
  }

  _Glyphs? _glyphs;
  Offset _origin = Offset.zero;
  double _height = 0;
  bool _stale = true;

  @override
  void performLayout() {
    super.performLayout();
    _stale = true;
  }

  void _measure() {
    if (!_stale) return;
    _stale = false;
    _glyphs = null;
    final p = _paragraphIn(child);
    if (p == null || !p.hasSize) return;
    final plain = _plain(p);
    if (plain == null) return;
    final layout = _mirror(p);
    final lines = layout.computeLineMetrics();
    _height = layout.height;
    layout.dispose();
    if (lines.length != 1) return;
    _origin = _originOf(p, this) + Offset(lines.first.left, 0);
    _glyphs = _Glyphs.of(plain.$2, p.textScaler);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final v = t;
    if (v >= 1 || _from.isEmpty || _from == _to) {
      context.paintChild(child, offset);
      return;
    }
    _measure();
    final g = _glyphs;
    if (g == null) {
      context.paintChild(child, offset);
      return;
    }
    final canvas = context.canvas;
    final origin = offset + _origin;
    final n = math.max(_from.length, _to.length);
    const stagger = 0.07;
    final total = 1 + stagger * (n - 1);
    final dir = _up ? -1.0 : 1.0;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          origin.dx - 1000,
          origin.dy,
          origin.dx + 1000,
          origin.dy + _height,
        ),
      );
    // Columns are counted from the right, so place values line up.
    for (var c = 0; c < n; c++) {
      final oi = _from.length - 1 - c, ni = _to.length - 1 - c;
      final was = oi >= 0 ? _from.codeUnitAt(oi) : 0x20;
      final now = ni >= 0 ? _to.codeUnitAt(ni) : 0x20;
      final x = origin.dx + ni * g.advance;
      if (was == now) {
        if (now != 0x20) g[now].paint(canvas, Offset(x, origin.dy));
        continue;
      }
      final e = Motion.land.transform(
        (v * total - c * stagger).clamp(0.0, 1.0),
      );
      if (was != 0x20 && e < 1) {
        g[was].paint(canvas, Offset(x, origin.dy + dir * e * _height));
      }
      if (now != 0x20 && e > 0) {
        g[now].paint(canvas, Offset(x, origin.dy - dir * (1 - e) * _height));
      }
    }
    canvas.restore();
  }
}

// --- Blocks that rise ------------------------------------------------------

/// A block that fades in as it rises a short way into place, and can grow
/// from slightly smaller.
class Rise extends SingleChildRenderObjectWidget {
  const Rise({
    super.key,
    required this.progress,
    this.distance = 28,
    this.grow = 0,
    required Widget super.child,
  });

  final ValueListenable<double> progress;
  final double distance;

  /// How much smaller it starts: 0.04 starts it at 96%.
  final double grow;

  @override
  RenderRise createRenderObject(BuildContext context) =>
      RenderRise(progress, distance, grow);

  @override
  void updateRenderObject(BuildContext context, RenderRise renderObject) {
    renderObject
      ..progress = progress
      ..distance = distance
      ..grow = grow;
  }
}

class RenderRise extends _RenderFollow {
  RenderRise(super.progress, this._distance, this._grow) {
    _fading = _isFading;
  }

  double _distance, _grow;

  set distance(double value) {
    if (value == _distance) return;
    _distance = value;
    markNeedsPaint();
  }

  set grow(double value) {
    if (value == _grow) return;
    _grow = value;
    markNeedsPaint();
  }

  // While it is partly see-through it paints through an opacity layer, and
  // says so, so that clips above it are applied to the layer too.
  late bool _fading;

  int get _alpha => (Curves.easeOut.transform(t.clamp(0.0, 1.0)) * 255).round();

  bool get _isFading {
    final a = _alpha;
    return a > 0 && a < 255;
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _fading;

  @override
  void changed() {
    final fading = _isFading;
    if (fading != _fading) {
      _fading = fading;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    changed();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    final v = t.clamp(0.0, 1.0);
    if (child == null || v <= 0) {
      layer = null;
      return;
    }
    if (v >= 1) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    final e = Motion.land.transform(v);
    final s = 1 - _grow * (1 - e);
    void place(PaintingContext context, Offset offset) {
      if (s == 1) {
        context.paintChild(child, offset);
        return;
      }
      final c = size.center(Offset.zero);
      context.pushTransform(
        needsCompositing,
        offset,
        Matrix4.diagonal3Values(s, s, 1)
          ..setTranslationRaw(c.dx * (1 - s), c.dy * (1 - s), 0),
        (context, offset) => context.paintChild(child, offset),
      );
    }

    final at = offset.translate(0, (1 - e) * _distance);
    final alpha = _alpha;
    if (alpha >= 255) {
      layer = null;
      place(context, at);
      return;
    }
    layer = context.pushOpacity(
      at,
      alpha,
      place,
      oldLayer: layer as OpacityLayer?,
    );
  }
}

// --- Scaling -----------------------------------------------------------------

/// Scales its child about its centre to 1 + [delta], by painting only.
class ScaleBy extends SingleChildRenderObjectWidget {
  const ScaleBy({super.key, required this.delta, required Widget super.child});

  final ValueListenable<double> delta;

  @override
  RenderScaleBy createRenderObject(BuildContext context) =>
      RenderScaleBy(delta);

  @override
  void updateRenderObject(BuildContext context, RenderScaleBy renderObject) {
    renderObject.progress = delta;
  }
}

class RenderScaleBy extends _RenderFollow {
  RenderScaleBy(super.progress);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final s = 1 + t;
    if ((s - 1).abs() < 0.0005) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    final c = size.center(Offset.zero);
    layer = context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(c.dx * (1 - s), c.dy * (1 - s), 0),
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }
}

/// Sinks a little while a finger is on it and springs back when let go. It
/// listens to raw pointers, so it never competes with the button inside.
class PressScale extends StatefulWidget {
  const PressScale({super.key, this.depth = 0.04, required this.child});

  /// How far it sinks: 0.04 = to 96%.
  final double depth;
  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
  );
  late final Derived _delta = Derived(
    _press,
    () => -widget.depth * _press.value,
  );
  Offset? _down;
  bool _still = false;

  // Lightly damped, so it overshoots by a hair on the way back.
  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 600,
    damping: 24,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _onDown(PointerDownEvent event) {
    if (_still) return;
    _down = event.position;
    _press.animateTo(
      1,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
    );
  }

  void _onMove(PointerMoveEvent event) {
    final down = _down;
    // A drag that starts here is a scroll, not a press.
    if (down != null && (event.position - down).distance > kTouchSlop) {
      _release();
    }
  }

  void _release([PointerEvent? _]) {
    if (_down == null) return;
    _down = null;
    _press.animateWith(
      SpringSimulation(_spring, _press.value, 0, _press.velocity),
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _release,
    onPointerCancel: _release,
    child: ScaleBy(delta: _delta, child: widget.child),
  );
}

/// Gives its child a quick pop whenever [value] goes up, like the bag count
/// taking a new item.
class PopOnRise extends StatefulWidget {
  const PopOnRise({super.key, required this.value, required this.child});

  final ValueListenable<double> value;
  final Widget child;

  @override
  State<PopOnRise> createState() => _PopOnRiseState();
}

class _PopOnRiseState extends State<PopOnRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );
  // Up to about 126% and back, settling without a wobble.
  late final Derived _delta = Derived(_pop, () {
    final v = _pop.value;
    return 0.45 * math.sin(math.pi * v) * (1 - v);
  });
  double _last = 0;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _last = widget.value.value;
    widget.value.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(PopOnRise old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      old.value.removeListener(_changed);
      widget.value.addListener(_changed);
      _last = widget.value.value;
    }
  }

  @override
  void dispose() {
    widget.value.removeListener(_changed);
    _pop.dispose();
    super.dispose();
  }

  void _changed() {
    final v = widget.value.value;
    if (v > _last && !_still) _pop.forward(from: 0);
    _last = v;
  }

  @override
  Widget build(BuildContext context) =>
      ScaleBy(delta: _delta, child: widget.child);
}

// ---------------------------------------------------------------------------
// On sight

/// Something that arrives the first time it is on screen: straight away if
/// it already is, or as scrolling brings it into view. [delay] holds it back
/// after that, so things can arrive one after another. With reduced motion
/// it is simply there.
abstract class OnSight extends StatefulWidget {
  const OnSight({
    super.key,
    this.delay = Duration.zero,
    required this.duration,
  });

  final Duration delay, duration;
}

abstract class OnSightState<T extends OnSight> extends State<T>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: widget.delay + widget.duration,
  );

  /// 0 until the delay has passed, then 0 to 1 over the duration.
  late final Animation<double> progress = _clock.drive(
    CurveTween(curve: Interval(_lead, 1)),
  );

  double get _lead {
    final total = (widget.delay + widget.duration).inMicroseconds;
    return total == 0 ? 0 : widget.delay.inMicroseconds / total;
  }

  ScrollPosition? _position;
  double _screen = 0;
  bool _seen = false, _looking = false;
  int _frames = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screen = MediaQuery.sizeOf(context).height;
    if (_seen) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _arrive(animate: false);
      return;
    }
    _watch(Scrollable.maybeOf(context)?.position);
    _frames = 120;
    _look();
  }

  @override
  void dispose() {
    _watch(null);
    _clock.dispose();
    super.dispose();
  }

  void _watch(ScrollPosition? position) {
    if (identical(position, _position)) return;
    _position?.removeListener(_look);
    _position = position;
    position?.addListener(_look);
  }

  // Looks once the frame has been laid out, when positions are real.
  void _look() {
    if (_looking || _seen) return;
    _looking = true;
    SchedulerBinding.instance.addPostFrameCallback(_check);
  }

  void _check(Duration _) {
    _looking = false;
    if (!mounted || _seen) return;
    final box = context.findRenderObject();
    if (box is RenderBox && box.attached && box.hasSize) {
      final top = box.localToGlobal(Offset.zero).dy;
      if (top < _screen - 32 && top + box.size.height > 0) {
        _arrive(animate: true);
        return;
      }
    }
    // Not on screen yet. Keep looking for a while, since a sheet or a page
    // may still be sliding in; after that only scrolling can bring it.
    if (_frames-- > 0) _look();
  }

  void _arrive({required bool animate}) {
    _seen = true;
    _watch(null);
    if (animate) {
      _clock.forward();
    } else {
      _clock.value = 1;
    }
  }
}

/// Text that rises line by line the first time it is on screen.
class RevealText extends OnSight {
  const RevealText(
    this.text, {
    super.key,
    required this.style,
    this.textKey,
    this.textAlign,
    this.stagger = 0.16,
    super.delay,
    super.duration = Motion.line,
  });

  final String text;
  final TextStyle style;
  final Key? textKey;
  final TextAlign? textAlign;
  final double stagger;

  @override
  State<RevealText> createState() => _RevealTextState();
}

class _RevealTextState extends OnSightState<RevealText> {
  @override
  Widget build(BuildContext context) => LineReveal(
    progress: progress,
    stagger: widget.stagger,
    child: Text(
      widget.text,
      key: widget.textKey,
      style: widget.style,
      textAlign: widget.textAlign,
    ),
  );
}

/// A monospaced label that types itself out the first time it is on screen.
class DecodeText extends OnSight {
  const DecodeText(
    this.text, {
    super.key,
    required this.style,
    this.textKey,
    super.delay,
    super.duration = Motion.decode,
  });

  final String text;
  final TextStyle style;
  final Key? textKey;

  @override
  State<DecodeText> createState() => _DecodeTextState();
}

class _DecodeTextState extends OnSightState<DecodeText> {
  @override
  Widget build(BuildContext context) => Decode(
    progress: progress,
    child: Text(widget.text, key: widget.textKey, style: widget.style),
  );
}

/// A block that rises and fades in the first time it is on screen. With
/// [rule], a hairline is drawn along its bottom edge from the left as it
/// arrives.
class RevealOnSight extends OnSight {
  const RevealOnSight({
    super.key,
    required this.child,
    this.distance = 28,
    this.grow = 0,
    this.rule,
    super.delay,
    super.duration = Motion.block,
  });

  final Widget child;
  final double distance, grow;
  final Color? rule;

  @override
  State<RevealOnSight> createState() => _RevealOnSightState();
}

class _RevealOnSightState extends OnSightState<RevealOnSight> {
  @override
  Widget build(BuildContext context) {
    final rule = widget.rule;
    return Rise(
      progress: progress,
      distance: widget.distance,
      grow: widget.grow,
      child: rule == null
          ? widget.child
          : CustomPaint(
              foregroundPainter: RulePainter(progress, rule),
              child: widget.child,
            ),
    );
  }
}

/// A whole number that counts up from zero the first time it is on screen.
/// Screen readers get the final figure.
class CountUpText extends OnSight {
  const CountUpText(
    this.value, {
    super.key,
    required this.style,
    required this.format,
    super.delay,
    super.duration = const Duration(milliseconds: 1400),
  });

  final int value;
  final TextStyle style;
  final String Function(int value) format;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

class _CountUpTextState extends OnSightState<CountUpText> {
  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.format(widget.value),
    excludeSemantics: true,
    child: AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        // Ease out, so the last digits settle slowly.
        final p = 1 - progress.value;
        final eased = 1 - p * p * p;
        return Text(
          widget.format((widget.value * eased).round()),
          style: widget.style,
        );
      },
    ),
  );
}

/// A hairline along the bottom edge, drawn from the left as [progress] goes
/// from 0 to 1.
class RulePainter extends CustomPainter {
  RulePainter(this.progress, this.color)
    : _paint = Paint()..color = color,
      super(repaint: progress);

  final ValueListenable<double> progress;
  final Color color;
  final Paint _paint;

  @override
  void paint(Canvas canvas, Size size) {
    final e = Motion.land.transform(progress.value.clamp(0.0, 1.0));
    if (e <= 0) return;
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 1, size.width * e, 1),
      _paint,
    );
  }

  @override
  bool shouldRepaint(RulePainter old) =>
      old.progress != progress || old.color != color;
}
