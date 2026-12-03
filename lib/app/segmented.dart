import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'tokens.dart';

/// A two-way switch, e.g. SOLID / X-RAY. The highlight slides with [value]
/// (0 = left, 1 = right) by repainting only.
class SegmentedToggle extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.left,
    required this.right,
    required this.value,
    required this.onChanged,
    required this.semanticsLabel,
  });

  final String left, right, semanticsLabel;
  final ValueListenable<double> value;

  /// Called with true when the right side is chosen.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget side(String text, bool isRight) => Expanded(
      child: GestureDetector(
        key: ValueKey('toggle-${text.toLowerCase()}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(isRight),
        child: Center(
          child: Text(
            text,
            style: KType.label.copyWith(color: KColors.paper, fontSize: 10),
          ),
        ),
      ),
    );
    return Semantics(
      label: semanticsLabel,
      toggled: value.value > 0.5,
      onTap: () => onChanged(value.value < 0.5),
      excludeSemantics: true,
      child: SizedBox(
        width: 156,
        height: 40,
        child: CustomPaint(
          painter: _TogglePainter(value),
          child: Row(children: [side(left, false), side(right, true)]),
        ),
      ),
    );
  }
}

class _TogglePainter extends CustomPainter {
  _TogglePainter(this.value) : super(repaint: value);

  final ValueListenable<double> value;
  final Paint _border = Paint()
    ..color = KColors.hairline
    ..style = PaintingStyle.stroke;
  final Paint _thumb = Paint()..color = KColors.graphite;
  final Paint _mark = Paint()..color = KColors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), _border);
    final w = size.width / 2;
    final x = value.value.clamp(0.0, 1.0) * w;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 3, 3, w - 6, size.height - 6),
        r,
      ),
      _thumb,
    );
    // A small amber tick under the chosen side.
    canvas.drawRect(
      Rect.fromLTWH(x + w / 2 - 6, size.height - 7, 12, 1.5),
      _mark,
    );
  }

  @override
  bool shouldRepaint(_TogglePainter oldDelegate) => oldDelegate.value != value;
}
