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
import 'package:flutter/rendering.dart';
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
