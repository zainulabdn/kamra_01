import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'tokens.dart';

/// A switch between a few views, e.g. SOLID / X-RAY / WIRE. The highlight
/// slides with [value] (0 = first option, 1 = second, ...) by repainting
/// only, so it can follow an animation between two options.
class SegmentedToggle extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.labels,
    required this.value,
    required this.onChanged,
    this.width = 64,
  });

  final List<String> labels;
  final ValueListenable<double> value;

  /// Called with the index of the option tapped.
  final ValueChanged<int> onChanged;

  /// Width of one option.
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width * labels.length,
      height: 40,
      child: CustomPaint(
        painter: _TogglePainter(value, labels.length),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: ValueListenableBuilder<double>(
                  valueListenable: value,
                  builder: (context, v, child) => Semantics(
                    button: true,
                    selected: v.round() == i,
                    label: '${labels[i]} view',
                    excludeSemantics: true,
                    onTap: () => onChanged(i),
                    child: child,
                  ),
                  child: GestureDetector(
                    key: ValueKey('toggle-${labels[i].toLowerCase()}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: Text(
                        labels[i],
                        style: KType.label.copyWith(
                          color: KColors.paper,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TogglePainter extends CustomPainter {
  _TogglePainter(this.value, this.count) : super(repaint: value);

  final ValueListenable<double> value;
  final int count;
  final Paint _border = Paint()
    ..color = KColors.hairline
    ..style = PaintingStyle.stroke;
  final Paint _thumb = Paint()..color = KColors.graphite;
  final Paint _mark = Paint()..color = KColors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), _border);
    final w = size.width / count;
    final x = value.value.clamp(0.0, count - 1.0) * w;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 3, 3, w - 6, size.height - 6),
        r,
      ),
      _thumb,
    );
    // A small amber tick under the chosen option.
    canvas.drawRect(
      Rect.fromLTWH(x + w / 2 - 6, size.height - 7, 12, 1.5),
      _mark,
    );
  }

  @override
  bool shouldRepaint(_TogglePainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.count != count;
}
