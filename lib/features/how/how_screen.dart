import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../debug/launch_flags.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../motion/reveal.dart';
import '../../motion/sliver_scrub.dart';
import '../product/product_scene.dart';
import 'how_scene.dart';

/// Opens the how-it's-made screen with a fade.
class HowRoute extends PageRouteBuilder<void> {
  HowRoute()
    : super(
        transitionDuration: const Duration(milliseconds: 450),
        reverseTransitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (context, animation, secondary) => const HowScreen(),
        transitionsBuilder: riseTransition,
      );
}

/// How the camera is drawn, one pass at a time: scroll, and the camera
/// (pinned, turning once) goes from bare vertices to the lit model.
class HowScreen extends StatefulWidget {
  const HowScreen({super.key});

  static const Key sceneKey = ValueKey('how-scene');

  /// The scrub lasts this many screen heights of scrolling.
  static const double scrubScreens = 2.6;

  @override
  State<HowScreen> createState() => HowScreenState();
}

class HowScreenState extends State<HowScreen> {
  final ScrollController _scroll = ScrollController();
  final ScrubState _scrub = ScrubState();
  final ValueNotifier<double> _top = ValueNotifier(1e6);

  @visibleForTesting
  ScrollController get scroll => _scroll;

  @visibleForTesting
  ScrubState get scrub => _scrub;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Screenshot helper: KAMRA_SCRUB also works here.
      if (kScrubTo >= 0 && _scroll.hasClients) {
        _scroll.jumpTo(_scrub.start + _scrub.distance * kScrubTo);
      }
      _onScroll();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _scrub.dispose();
    _top.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted) return;
    _top.value = scrubSectionTop(
      _scrub,
      _scroll.hasClients ? _scroll.offset : 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    final inset = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    return Material(
      color: KColors.ink,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: RepaintBoundary(
              key: HowScreen.sceneKey,
              child: CustomPaint(
                painter: HowScenePainter(
                  engine: engine,
                  progress: _scrub.progress,
                  top: _top,
                ),
              ),
            ),
          ),
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              _onScroll();
              return false;
            },
            child: CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      KSpace.l,
                      inset.top + 88,
                      KSpace.l,
                      KSpace.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const DecodeText(
                          'HOW IT IS MADE',
                          style: KType.label,
                          delay: Duration(milliseconds: 120),
                        ),
                        const SizedBox(height: KSpace.s),
                        const RevealText(
                          'Drawn from\nnothing, every\nframe.',
                          style: KType.headline,
                          delay: Duration(milliseconds: 180),
                          duration: Duration(milliseconds: 900),
                        ),
                        const SizedBox(height: KSpace.m),
                        RevealText(
                          'No 3D files, no 3D engine, no pictures. The '
                          'camera is a list of numbers that Dart turns '
                          'into a picture sixty times a second. Scroll to '
                          'watch it happen, one pass at a time.',
                          style: KType.body.copyWith(color: KColors.paperDim),
                          delay: const Duration(milliseconds: 360),
                          duration: const Duration(milliseconds: 1000),
                          stagger: 0.12,
                        ),
                      ],
                    ),
                  ),
                ),
                SliverScrub(
                  scrubDistance: size.height * HowScreen.scrubScreens,
                  state: _scrub,
                  child: _HowSection(progress: _scrub.progress, engine: engine),
                ),
                SliverToBoxAdapter(child: _Numbers(engine: engine)),
              ],
            ),
          ),
          // A fade behind the top bar.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: inset.top + 64,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [KColors.ink, KColors.ink, Color(0x000A0A0B)],
                    stops: [0, 0.62, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: inset.top + KSpace.xs,
            left: KSpace.s,
            right: KSpace.l,
            child: Row(
              children: [
                BackChevron(onPressed: () => Navigator.of(context).maybePop()),
                const Spacer(),
                const DecodeText(
                  '05 / PIPELINE',
                  style: KType.label,
                  delay: Duration(milliseconds: 200),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What sits over the pinned camera: the caption of the pass the scrub has
/// reached, with its live figure, and a rail. Nothing is rebuilt while you
/// scroll; Flow and the painters follow the progress.
class _HowSection extends StatelessWidget {
  const _HowSection({required this.progress, required this.engine});

  final ValueListenable<double> progress;
  final KamraEngine engine;

  static void _stage(LcdBuffer b, double p) => b
    ..addInt(
      (p * howStages.length).floor().clamp(0, howStages.length - 1) + 1,
      minDigits: 2,
    )
    ..addText('/')
    ..addInt(howStages.length, minDigits: 2);

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    return Semantics(
      label:
          'How the camera is drawn. Scroll through the passes: '
          '${[for (final s in howStages) s.title].join(', ')}.',
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: KSpace.l,
            right: 72,
            bottom: inset.bottom + KSpace.xl,
            height: 210,
            child: Flow(
              delegate: _CaptionFlow(progress),
              children: [
                for (var i = 0; i < howStages.length; i++)
                  _Caption(
                    index: i,
                    stage: howStages[i],
                    engine: engine,
                    progress: progress,
                  ),
              ],
            ),
          ),
          Positioned(
            right: KSpace.l,
            top: inset.top + 84,
            bottom: inset.bottom + KSpace.xl,
            width: 64,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                LcdValue(
                  key: const ValueKey('how-stage'),
                  value: progress,
                  format: _stage,
                  cells: 5,
                  height: 13,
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
    required this.stage,
    required this.engine,
    required this.progress,
  });

  final int index;
  final HowStage stage;
  final KamraEngine engine;
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) {
    // The words rise and sink with the scrub, unless motion is reduced.
    final ValueListenable<double> weight =
        MediaQuery.disableAnimationsOf(context)
        ? kAlwaysCompleteAnimation
        : Derived(progress, () => howStageWeight(index, progress.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            LcdValue(
              value: progress,
              format: (b, _) => stage.figure(engine, b),
              cells: 5,
              height: 20,
              color: KColors.amber,
            ),
            const SizedBox(width: KSpace.s),
            Text(stage.unit, style: KType.label),
          ],
        ),
        const SizedBox(height: KSpace.s),
        // The words rise as the pass comes in and sink as it goes.
        LineReveal(
          progress: weight,
          child: Text(
            stage.title,
            style: KType.headline.copyWith(fontSize: 34),
          ),
        ),
        const SizedBox(height: KSpace.s),
        LineReveal(
          progress: weight,
          stagger: 0.2,
          child: Text(
            stage.body,
            style: KType.body.copyWith(color: KColors.paperDim, fontSize: 16),
          ),
        ),
      ],
    );
  }
}

class _CaptionFlow extends FlowDelegate {
  _CaptionFlow(this.progress)
    : _transforms = [for (final _ in howStages) Matrix4.identity()],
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
      final weight = howStageWeight(i, p);
      if (weight <= 0.01) continue;
      final y = context.size.height - context.getChildSize(i)!.height;
      context.paintChild(
        i,
        transform: _transforms[i]
          ..setTranslationRaw(0, y + (1 - weight) * 12, 0),
        opacity: weight,
      );
    }
  }

  @override
  bool shouldRepaint(_CaptionFlow oldDelegate) =>
      oldDelegate.progress != progress;
}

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
    canvas
      ..drawRect(Rect.fromLTWH(x, 0, 1, size.height), _track)
      ..drawRect(Rect.fromLTWH(x, 0, 1, size.height * p), _done);
    final n = howStages.length;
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

/// The end of the screen: the counts that matter, and the way back.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.engine});

  final KamraEngine engine;

  String _thousands(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    final figures = [
      (engine.kit.model.triangleCount, 'TRIANGLES'),
      (engine.kit.cloud.count, 'POINTS'),
      (1, 'DRAW CALL'),
      (0, 'IMAGE FILES'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        KSpace.l,
        KSpace.xl,
        KSpace.l,
        inset.bottom + KSpace.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DecodeText('BY THE NUMBERS', style: KType.label),
          const SizedBox(height: KSpace.m),
          for (var row = 0; row < 2; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: KSpace.l),
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The figures count up as they come into view.
                          CountUpText(
                            figures[row * 2 + col].$1,
                            format: _thousands,
                            style: KType.headline.copyWith(fontSize: 40),
                            delay: Duration(milliseconds: 90 * (row * 2 + col)),
                          ),
                          DecodeText(
                            figures[row * 2 + col].$2,
                            style: KType.label,
                            delay: Duration(
                              milliseconds: 200 + 90 * (row * 2 + col),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          RevealText(
            'Everything in this app is drawn this way: the camera, the '
            'lenses, the points, the bokeh, even the icon on your home '
            'screen.',
            style: KType.body.copyWith(color: KColors.paperDim),
            stagger: 0.12,
          ),
          const SizedBox(height: KSpace.l),
          RevealOnSight(
            delay: const Duration(milliseconds: 160),
            distance: 18,
            child: KPill(
              key: const ValueKey('how-back'),
              label: 'Back',
              primary: false,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}
