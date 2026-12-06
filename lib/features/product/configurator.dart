import 'package:flutter/material.dart';

import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../engine/finishes.dart';
import '../../motion/reveal.dart';
import '../../store/catalog.dart';

/// The two choices on the product page: the finish (three swatches) and
/// the lens (28, 35 or 90). The page does the work; this only shows the
/// choices and reports taps.
class Configurator extends StatelessWidget {
  const Configurator({super.key, required this.onFinish, required this.onLens});

  final ValueChanged<int> onFinish, onLens;

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    Widget heading(
      String label,
      ValueNotifier<int> value,
      String Function(int) name,
    ) => Row(
      children: [
        Text(label, style: KType.label),
        const Spacer(),
        // The choice and its price roll over like a readout.
        ValueListenableBuilder<int>(
          valueListenable: value,
          builder: (context, v, _) => RollText(
            name(v),
            style: KType.label.copyWith(color: KColors.paper),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('FINISH', engine.finish, (i) => kFinishes[i].name),
        const SizedBox(height: KSpace.s),
        ValueListenableBuilder<int>(
          valueListenable: engine.finish,
          builder: (context, chosen, _) => Row(
            children: [
              for (var i = 0; i < kFinishes.length; i++)
                _Swatch(
                  finish: kFinishes[i],
                  selected: i == chosen,
                  onTap: () => onFinish(i),
                ),
            ],
          ),
        ),
        const SizedBox(height: KSpace.l),
        heading(
          'LENS',
          engine.lens,
          (i) => '${kLenses[i].label} · ${formatPrice(cameraPrice(i))}',
        ),
        const SizedBox(height: KSpace.s),
        ValueListenableBuilder<int>(
          valueListenable: engine.lens,
          builder: (context, chosen, _) => Row(
            children: [
              for (var i = 0; i < kLenses.length; i++) ...[
                if (i > 0) const SizedBox(width: KSpace.s),
                _LensChip(
                  lens: kLenses[i],
                  selected: i == chosen,
                  onTap: () => onLens(i),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A round swatch: the top plate's colour over the body's.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.finish,
    required this.selected,
    required this.onTap,
  });

  final Finish finish;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Finish ${finish.name.toLowerCase()}',
      excludeSemantics: true,
      child: PressScale(
        depth: 0.08,
        child: GestureDetector(
          key: ValueKey('finish-${finish.name.toLowerCase()}'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 48,
            // The amber ring grows out of the swatch when it is chosen.
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: selected ? 1 : 0),
              duration: const Duration(milliseconds: 420),
              curve: Motion.land,
              builder: (context, ring, _) =>
                  CustomPaint(painter: _SwatchPainter(finish, ring)),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.finish, this.ring);

  final Finish finish;

  /// 0 = not chosen, 1 = chosen: the ring's size and strength.
  final double ring;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.height / 2, size.height / 2);
    const r = 14.0;
    final circle = Rect.fromCircle(center: c, radius: r);
    canvas
      ..save()
      ..clipPath(Path()..addOval(circle))
      ..drawRect(
        Rect.fromLTRB(circle.left, circle.top, circle.right, c.dy - 3),
        Paint()..color = Color(finish.top),
      )
      ..drawRect(
        Rect.fromLTRB(circle.left, c.dy - 3, circle.right, circle.bottom),
        Paint()..color = Color(finish.body),
      )
      ..restore()
      ..drawCircle(
        c,
        r,
        Paint()
          ..color = KColors.hairline
          ..style = PaintingStyle.stroke,
      );
    if (ring > 0.01) {
      canvas.drawCircle(
        c,
        r + 4 * ring,
        Paint()
          ..color = KColors.amber.withValues(alpha: ring.clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.finish != finish || old.ring != ring;
}

/// A lens choice: its focal length large, its aperture small.
class _LensChip extends StatelessWidget {
  const _LensChip({
    required this.lens,
    required this.selected,
    required this.onTap,
  });

  final LensSpec lens;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = lens.label.split(' ').last;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Lens ${lens.focal} millimetre, $f',
      excludeSemantics: true,
      child: PressScale(
        depth: 0.05,
        child: GestureDetector(
          key: ValueKey('lens-${lens.focal}'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 84,
            height: 48,
            // The two sizes of type share a baseline; the pair as a whole
            // sits in the middle of the pill.
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: selected ? KColors.graphite : null,
              shape: StadiumBorder(
                side: BorderSide(
                  color: selected ? KColors.amber : KColors.hairline,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('${lens.focal}', style: KType.mono.copyWith(fontSize: 17)),
                const SizedBox(width: 4),
                Text(f, style: KType.label.copyWith(fontSize: 9)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
