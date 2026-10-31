import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/tokens.dart';
import '../../engine/lcd.dart';
import '../../motion/reveal.dart';
import 'exploded_view.dart';

/// What sits on top of the exploded camera while it is pinned: the caption
/// for the part of the lens the scrub has reached, and a rail on the right
/// with the progress in LCD digits. Everything follows `progress` by
/// repainting; nothing is rebuilt while you scroll.
class ExplodedSection extends StatelessWidget {
  const ExplodedSection({
    super.key,
    required this.progress,
    this.bottomInset = 0,
  });

  final ValueListenable<double> progress;

  /// Space at the bottom taken by something pinned over the page.
  final double bottomInset;

  static void _percent(LcdBuffer b, double p) =>
      b.addInt((p * 100).round(), minDigits: 3);

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    return Semantics(
      label:
          'Exploded view of the lens. Scroll to take it apart: '
          '${[for (final c in explodedCaptions) c.title].join(', ')}.',
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: KSpace.l,
            top: inset.top + 68,
            child: const DecodeText('02 / EXPLODED', style: KType.label),
          ),
          // Captions: all five are laid out once, in the same place, and
          // Flow fades each in for its part of the scrub.
          Positioned(
            left: KSpace.l,
            right: 72,
            bottom: inset.bottom + bottomInset + KSpace.l,
            height: 190,
            child: Flow(
              delegate: _CaptionFlowDelegate(progress),
              children: [
                for (var i = 0; i < explodedCaptions.length; i++)
                  _Caption(
                    index: i,
                    caption: explodedCaptions[i],
                    progress: progress,
                  ),
              ],
            ),
          ),
          // Rail.
          Positioned(
            right: KSpace.l,
            top: inset.top + 120,
            bottom: inset.bottom + bottomInset + KSpace.l,
            width: 44,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                LcdValue(
                  key: const ValueKey('scrub-percent'),
                  value: progress,
                  format: _percent,
                  cells: 3,
                  height: 14,
                  color: KColors.amber,
                ),
                const SizedBox(height: KSpace.m),
                Expanded(
                  child: CustomPaint(
                    size: const Size(44, double.infinity),
                    painter: _RailPainter(progress),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({
    required this.index,
    required this.caption,
    required this.progress,
  });

  final int index;
  final ExplodedCaption caption;
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) {
    final ValueListenable<double> weight =
        MediaQuery.disableAnimationsOf(context)
        ? kAlwaysCompleteAnimation
        : Derived(
            progress,
            () => ExplodedView.captionWeight(index, progress.value),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        LcdText(
          '0${index + 1}',
          height: 13,
          color: KColors.amber,
          semanticsLabel: 'Part ${index + 1} of ${explodedCaptions.length}',
        ),
        const SizedBox(height: KSpace.s),
        // The words rise as the scrub reaches this part and sink as it
        // moves on, in step with the finger.
        LineReveal(
          progress: weight,
          child: Text(
            caption.title,
            style: KType.headline.copyWith(fontSize: 34),
          ),
        ),
        const SizedBox(height: KSpace.s),
        LineReveal(
          progress: weight,
          stagger: 0.2,
          child: Text(
            caption.body,
            style: KType.body.copyWith(color: KColors.paperDim, fontSize: 16),
          ),
        ),
      ],
    );
  }
}

class _CaptionFlowDelegate extends FlowDelegate {
  _CaptionFlowDelegate(this.progress)
    : _transforms = [
        for (var i = 0; i < explodedCaptions.length; i++) Matrix4.identity(),
      ],
      super(repaint: progress);

  final ValueListenable<double> progress;
  final List<Matrix4> _transforms;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    final p = progress.value;
    for (var i = 0; i < context.childCount; i++) {
      final weight = ExplodedView.captionWeight(i, p);
      if (weight <= 0) continue;
      // Anchored to the bottom, rising a few pixels as it appears.
      final y = context.size.height - context.getChildSize(i)!.height;
      context.paintChild(
        i,
        transform: _transforms[i]
          ..setTranslationRaw(0, y + (1 - weight) * 10, 0),
        opacity: weight,
      );
    }
  }

  @override
  bool shouldRepaint(_CaptionFlowDelegate oldDelegate) =>
      oldDelegate.progress != progress;
}

/// A vertical hairline with a tick at each caption boundary and a marker
/// that travels down it with the scrub.
class _RailPainter extends CustomPainter {
  _RailPainter(this.progress) : super(repaint: progress);

  final ValueListenable<double> progress;
  final Paint _track = Paint()..color = KColors.hairline;
  final Paint _done = Paint()..color = KColors.paper;
  final Paint _marker = Paint()..color = KColors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - 1;
    final p = progress.value.clamp(0.0, 1.0);
    canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), _track);
    canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height * p), _done);
    final n = explodedCaptions.length;
    for (var i = 0; i <= n; i++) {
      final y = size.height * i / n;
      canvas.drawRect(
        Rect.fromLTWH(x - 6, y - 0.5, 7, 1),
        i / n <= p ? _done : _track,
      );
    }
    canvas.drawRect(Rect.fromLTWH(x - 12, size.height * p - 1, 13, 2), _marker);
  }

  @override
  bool shouldRepaint(_RailPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
