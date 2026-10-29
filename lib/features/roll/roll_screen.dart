import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../motion/haptics.dart';
import '../../motion/reveal.dart';
import '../../store/roll.dart';
import '../shoot/street_scene.dart';

/// Opens the roll.
class RollRoute extends PageRouteBuilder<void> {
  RollRoute()
    : super(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondary) => const RollScreen(),
        transitionsBuilder: riseTransition,
      );
}

/// "F2.8 · 1/30 · ISO 3200".
String exifLine(ShotSettings s) {
  final f = s.fNumber == s.fNumber.roundToDouble()
      ? s.fNumber.toStringAsFixed(0)
      : '${s.fNumber}';
  final t = s.shutter >= 1
      ? '${s.shutter.round()}S'
      : '1/${(1 / s.shutter).round()}';
  return 'F$f · $t · ISO ${s.iso}';
}

/// The roll as a contact sheet: every frame, redrawn from its settings.
class RollScreen extends StatelessWidget {
  const RollScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final roll = KamraScope.of(context).roll;
    final inset = MediaQuery.paddingOf(context);
    return Material(
      color: KColors.ink,
      child: ListenableBuilder(
        listenable: roll,
        builder: (context, _) {
          final shots = roll.shots;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    KSpace.s,
                    inset.top + KSpace.xs,
                    KSpace.l,
                    0,
                  ),
                  child: Row(
                    children: [
                      BackChevron(
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const Spacer(),
                      LcdText(
                        '${roll.count.toString().padLeft(2, '0')}/${Roll.length}',
                        height: 14,
                        color: KColors.amber,
                        semanticsLabel:
                            '${roll.count} of ${Roll.length} frames',
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KSpace.l,
                    KSpace.m,
                    KSpace.l,
                    KSpace.l,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const DecodeText(
                        'ROLL',
                        style: KType.label,
                        delay: Duration(milliseconds: 120),
                      ),
                      const SizedBox(height: KSpace.s),
                      RevealText(
                        shots.isEmpty ? 'No frames yet.' : 'Contact sheet.',
                        style: KType.headline,
                        delay: const Duration(milliseconds: 180),
                      ),
                      const SizedBox(height: KSpace.s),
                      RevealText(
                        shots.isEmpty
                            ? 'Go out and shoot. Every frame lands here.'
                            : 'Each frame is stored as the settings it was '
                                  'taken with, and drawn again now.',
                        style: KType.body.copyWith(color: KColors.paperDim),
                        delay: const Duration(milliseconds: 300),
                      ),
                    ],
                  ),
                ),
              ),
              if (shots.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    KSpace.l,
                    0,
                    KSpace.l,
                    inset.bottom + KSpace.xl,
                  ),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: KSpace.m,
                          crossAxisSpacing: KSpace.m,
                          childAspectRatio: 0.56,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => RevealOnSight(
                        delay: Duration(
                          milliseconds: i < 4 ? 360 + 90 * i : 90 * (i % 2),
                        ),
                        distance: 36,
                        grow: 0.04,
                        child: _FrameTile(
                          // Newest first.
                          shot: shots[shots.length - 1 - i],
                          onTap: () => Navigator.of(context).push(
                            PageRouteBuilder<void>(
                              transitionDuration: const Duration(
                                milliseconds: 300,
                              ),
                              pageBuilder: (context, a, b) =>
                                  PhotoView(initial: shots.length - 1 - i),
                              transitionsBuilder: (context, a, b, child) =>
                                  FadeTransition(opacity: a, child: child),
                            ),
                          ),
                        ),
                      ),
                      childCount: shots.length,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FrameTile extends StatelessWidget {
  const _FrameTile({required this.shot, required this.onTap});

  final Shot shot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Frame ${shot.frame}, ${exifLine(shot.settings)}',
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('frame-${shot.frame}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LcdText(
              shot.frame.toString().padLeft(2, '0'),
              height: 12,
              color: KColors.amber,
            ),
            const SizedBox(height: KSpace.xs),
            Expanded(
              child: CustomPaint(
                size: Size.infinite,
                painter: _FilmPainter(shot.settings),
              ),
            ),
            const SizedBox(height: KSpace.xs),
            Text(
              exifLine(shot.settings),
              style: KType.label.copyWith(fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }
}

/// A frame on a strip of film: sprocket holes down both sides and the
/// photo between them.
class _FilmPainter extends CustomPainter {
  _FilmPainter(this.settings);

  final ShotSettings settings;
  static final StreetPainter _street = StreetPainter(kStreet);
  static final Paint _film = Paint()..color = const Color(0xFF16161A);
  static final Paint _hole = Paint()..color = KColors.ink;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      _film,
    );
    const rail = 12.0;
    for (var y = 6.0; y < size.height - 8; y += 14) {
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(3, y, 6, 8),
            const Radius.circular(1.5),
          ),
          _hole,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(size.width - 9, y, 6, 8),
            const Radius.circular(1.5),
          ),
          _hole,
        );
    }
    // The photo, upright 2:3, between the rails.
    final w = size.width - 2 * rail;
    final h = w * 1.5;
    final photo = Rect.fromLTWH(rail, (size.height - h) / 2, w, h);
    _street.paint(canvas, photo, settings);
  }

  @override
  bool shouldRepaint(_FilmPainter old) => old.settings != settings;
}

/// One frame at a time, full size, swiping between them. A frame seen for
/// the first time develops: it starts as a negative and turns positive.
class PhotoView extends StatefulWidget {
  const PhotoView({super.key, required this.initial});

  /// Index into the roll's shots.
  final int initial;

  @override
  State<PhotoView> createState() => _PhotoViewState();
}

class _PhotoViewState extends State<PhotoView>
    with SingleTickerProviderStateMixin {
  late final PageController _pages = PageController(
    initialPage: widget.initial,
  );
  late final AnimationController _develop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final Roll _roll = KamraScope.of(context).roll;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _page = widget.initial;
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeDevelop());
  }

  @override
  void dispose() {
    _pages.dispose();
    _develop.dispose();
    super.dispose();
  }

  void _maybeDevelop() {
    if (!mounted) return;
    final shot = _roll.shots[_page];
    if (shot.developed) {
      _develop.value = 1;
      return;
    }
    shot.developed = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _develop.value = 1;
    } else {
      Haptics.toggle();
      _develop.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    final shots = _roll.shots;
    return Material(
      color: KColors.ink,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            itemCount: shots.length,
            onPageChanged: (i) {
              _page = i;
              _maybeDevelop();
            },
            itemBuilder: (context, i) {
              final shot = shots[i];
              final s = shot.settings;
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  KSpace.l,
                  inset.top + 64,
                  KSpace.l,
                  inset.bottom + KSpace.l,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: CustomPaint(
                            key: ValueKey('photo-${shot.frame}'),
                            painter: _PhotoPainter(
                              s,
                              i == _page ? _develop : kAlwaysCompleteAnimation,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: KSpace.m),
                    Row(
                      children: [
                        LcdText(
                          shot.frame.toString().padLeft(2, '0'),
                          height: 16,
                          color: KColors.amber,
                        ),
                        const SizedBox(width: KSpace.m),
                        Expanded(
                          child: Text(
                            '${exifLine(s)} · ${kLenses[s.lens].focal} MM · '
                            '${s.focus >= 99 ? 'INF' : '${s.focus.toStringAsFixed(1)} M'}',
                            style: KType.label.copyWith(color: KColors.paper),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          Positioned(
            top: inset.top + KSpace.xs,
            left: KSpace.s,
            child: BackChevron(
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoPainter extends CustomPainter {
  _PhotoPainter(this.settings, this.develop) : super(repaint: develop);

  final ShotSettings settings;
  final Animation<double> develop;
  static final StreetPainter _street = StreetPainter(kStreet);
  final Paint _layer = Paint();

  // A colour negative: inverted, under an orange mask.
  static const List<double> _negative = [
    -0.9, 0, 0, 0, 255, //
    0, -0.75, 0, 0, 190, //
    0, 0, -0.55, 0, 120, //
    0, 0, 0, 1, 0,
  ];
  static const List<double> _positive = [
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(develop.value.clamp(0.0, 1.0));
    final rect = Offset.zero & size;
    if (t >= 1) {
      _street.paint(canvas, rect, settings);
      return;
    }
    canvas.saveLayer(
      rect,
      _layer
        ..colorFilter = ColorFilter.matrix([
          for (var i = 0; i < 20; i++)
            _negative[i] + (_positive[i] - _negative[i]) * t,
        ]),
    );
    _street.paint(canvas, rect, settings);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      old.settings != settings || old.develop != develop;
}
