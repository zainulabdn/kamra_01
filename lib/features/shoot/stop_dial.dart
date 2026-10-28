import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/tokens.dart';
import '../../motion/haptics.dart';

/// A camera dial laid flat: a label, the value in LCD digits and a strip of
/// stops. Drag along the strip (or tap a stop) and it clicks from one stop
/// to the next with a haptic tick. The value repaints; nothing rebuilds
/// while you drag.
class StopDial extends StatefulWidget {
  const StopDial({
    super.key,
    required this.label,
    required this.count,
    required this.index,
    required this.format,
    required this.spoken,
    required this.onChanged,
  });

  final String label;

  /// Number of stops.
  final int count;

  /// The selected stop, as a double so the LCD can follow it.
  final ValueListenable<double> index;

  /// Writes the value of a stop (given as a double index) into the LCD.
  final LcdFormat format;

  /// What a screen reader says for a stop.
  final String Function(int index) spoken;

  final ValueChanged<int> onChanged;

  /// Pixels of drag per stop.
  static const double stepPixels = 24;

  @override
  State<StopDial> createState() => _StopDialState();
}

class _StopDialState extends State<StopDial> {
  double _drag = 0;

  int get _index => widget.index.value.round();

  void _set(int next) {
    next = next.clamp(0, widget.count - 1);
    if (next == _index) return;
    Haptics.tick();
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(width: 66, child: Text(widget.label, style: KType.label)),
          SizedBox(
            width: 100,
            child: LcdValue(
              value: widget.index,
              format: widget.format,
              cells: 7,
              height: 14,
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<double>(
              valueListenable: widget.index,
              builder: (context, v, child) => Semantics(
                label: widget.label.toLowerCase(),
                value: widget.spoken(v.round()),
                increasedValue: v.round() < widget.count - 1
                    ? widget.spoken(v.round() + 1)
                    : null,
                decreasedValue: v.round() > 0
                    ? widget.spoken(v.round() - 1)
                    : null,
                // At either end there is nowhere to go: no action, no value.
                onIncrease: v.round() < widget.count - 1
                    ? () => _set(v.round() + 1)
                    : null,
                onDecrease: v.round() > 0 ? () => _set(v.round() - 1) : null,
                slider: true,
                child: child,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  key: ValueKey('dial-${widget.label.toLowerCase()}'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _drag = 0,
                  onHorizontalDragUpdate: (d) {
                    _drag += d.primaryDelta!;
                    while (_drag >= StopDial.stepPixels) {
                      _drag -= StopDial.stepPixels;
                      _set(_index + 1);
                    }
                    while (_drag <= -StopDial.stepPixels) {
                      _drag += StopDial.stepPixels;
                      _set(_index - 1);
                    }
                  },
                  onTapUp: (d) {
                    final w = constraints.maxWidth;
                    if (widget.count < 2 || w <= 0) return;
                    _set((d.localPosition.dx / w * (widget.count - 1)).round());
                  },
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, 44),
                    painter: _StripPainter(widget.index, widget.count),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.index, this.count) : super(repaint: index);

  final ValueListenable<double> index;
  final int count;
  final Paint _tick = Paint()..color = KColors.paperDim;
  final Paint _base = Paint()..color = KColors.hairline;
  final Paint _on = Paint()..color = KColors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawRect(Rect.fromLTWH(0, y + 7, size.width, 1), _base);
    if (count < 2) return;
    final step = (size.width - 4) / (count - 1);
    final chosen = index.value.round();
    for (var i = 0; i < count; i++) {
      final x = 2 + i * step;
      final on = i == chosen;
      canvas.drawRect(
        Rect.fromLTWH(
          x - (on ? 1 : 0.5),
          y + (on ? -9 : -3),
          on ? 2 : 1,
          on ? 16 : 10,
        ),
        on ? _on : _tick,
      );
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.index != index || old.count != count;
}
