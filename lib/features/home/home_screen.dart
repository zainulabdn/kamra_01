import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../app/wordmark.dart';
import '../../debug/launch_flags.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../motion/parallax_flow.dart';
import '../bag/bag_sheet.dart';
import '../boot/boot_sequence.dart';
import '../product/product_page.dart';
import 'hero_cards.dart';
import 'home_layout.dart';
import 'home_scene.dart';

/// Home: three hero cards in a pager, each with a live 3D product.
///
/// Everything that moves while you swipe is painted from the pager position
/// (a Listenable): the 3D scene, the parallax text, the LCD counter and the
/// progress line. No widget is rebuilt.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// Key of the repaint boundary around the 3D scene (used by tests).
  static const Key sceneKey = ValueKey('home-scene');
  static const Key pagerKey = ValueKey('home-pager');

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ScrollController _pager = ScrollController();
  final ValueNotifier<double> _page = ValueNotifier(0);
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _width = 1;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  /// Radians per second the hero turns while nobody touches it.
  static const double idleSpin = 0.22;

  @visibleForTesting
  ValueNotifier<double> get page => _page;

  @visibleForTesting
  int buildCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pager.addListener(_onScroll);
    _ticker = createTicker(_onTick)..start();
    if (kStartCard != 0 || kOpenProduct || kOpenBag > 0) {
      // Screenshot helpers: jump to a card, open the product page, or fill
      // the bag and open it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pager.jumpTo(_width * kStartCard);
        if (kOpenProduct) _explore(kStartCard);
        if (kOpenBag > 0) {
          KamraScope.of(context).bagCount.value = kOpenBag.toDouble();
          showBagSheet(context);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _pager.dispose();
    _page.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
    }
  }

  void _onScroll() => _page.value = _pager.offset / _width;

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    final engine = KamraScope.of(context);
    if (!_reduceMotion) _time.value += dt;
    // While the product page has the camera, leave its pose alone.
    if (engine.heroOwner.value != KamraEngine.homeOwnsHero) return;
    final hero = engine.hero;
    final ease = 1 - math.exp(-dt * 3);
    hero
      // With reduced motion the camera does not turn on its own.
      ..yaw += _reduceMotion ? 0 : dt * idleSpin
      // Ease back to the resting tilt after a visit to the product page.
      ..pitch += (BootSequence.pitch - hero.pitch) * ease
      ..explode += (0 - hero.explode) * ease
      ..markChanged();
  }

  void _explore(int card) {
    final engine = KamraScope.of(context);
    // Cards 0 and 2 hand their product over so it can glide; the lens card
    // has no counterpart on the product page and simply cross-fades.
    engine.xray.value = card == 2 ? 1 : 0;
    if (card != 1) engine.heroOwner.value = KamraEngine.productOwnsHero;
    Navigator.of(context).push(ProductRoute(card: card));
  }

  static void _counter(LcdBuffer b, double page) => b
    ..addInt(page.round() + 1, minDigits: 2)
    ..addText(' / ')
    ..addInt(heroCards.length, minDigits: 2);

  @override
  Widget build(BuildContext context) {
    buildCount++;
    final engine = KamraScope.of(context);
    final inset = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final w = _width = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              // 1. The 3D products.
              RepaintBoundary(
                key: HomeScreen.sceneKey,
                child: CustomPaint(
                  painter: HomeScenePainter(
                    engine: engine,
                    page: _page,
                    time: _time,
                    insetTop: inset.top,
                    bottomReserve:
                        inset.bottom +
                        HomeLayout.bottomReserve(
                          w,
                          MediaQuery.textScalerOf(context),
                        ),
                  ),
                ),
              ),
              // 2. The pager itself: an empty strip three screens wide. It
              //    only supplies the swipe, the snap and the scroll position.
              Semantics(
                label: 'Featured, ${heroCards.length} cards. Swipe to browse.',
                child: SingleChildScrollView(
                  key: HomeScreen.pagerKey,
                  controller: _pager,
                  scrollDirection: Axis.horizontal,
                  physics: const PageScrollPhysics(),
                  child: SizedBox(width: w * heroCards.length, height: h),
                ),
              ),
              // 3. The card text, one layer at a time, positioned by Flow.
              Flow(
                delegate: ParallaxFlowDelegate(
                  page: _page,
                  cards: heroCards.length,
                  // Label, headline, copy, button row: nearer layers faster.
                  speeds: const [1.0, 1.12, 1.26, 1.42],
                  gaps: HomeLayout.gaps,
                  left: HomeLayout.side,
                  bottom: inset.bottom + HomeLayout.underBlock,
                ),
                children: [
                  for (var i = 0; i < heroCards.length; i++) ...[
                    IgnorePointer(
                      child: Text(heroCards[i].label, style: KType.label),
                    ),
                    IgnorePointer(
                      child: Text(heroCards[i].headline, style: KType.headline),
                    ),
                    IgnorePointer(
                      child: Text(
                        heroCards[i].copy,
                        style: HomeLayout.copyStyle,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KPill(
                          key: ValueKey('explore-$i'),
                          label: 'Explore',
                          semanticsLabel:
                              'Explore, ${heroCards[i].label.substring(5)}',
                          onPressed: () => _explore(i),
                        ),
                        const SizedBox(width: KSpace.m),
                        const IgnorePointer(
                          child: Text(kPrice, style: KType.mono),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              // 4. Top bar.
              Positioned(
                top: inset.top + KSpace.xs,
                left: KSpace.l,
                right: KSpace.l,
                child: Row(
                  children: [
                    const Wordmark(),
                    const Spacer(),
                    BagPill(onPressed: () => showBagSheet(context)),
                  ],
                ),
              ),
              // 5. Frame counter and progress line.
              Positioned(
                left: KSpace.l,
                right: KSpace.l,
                bottom: inset.bottom + KSpace.l,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      LcdValue(
                        value: _page,
                        format: _counter,
                        cells: 7,
                        height: 13,
                      ),
                      const SizedBox(width: KSpace.m),
                      Expanded(
                        child: CustomPaint(
                          size: const Size.fromHeight(13),
                          painter: PagerProgressPainter(
                            page: _page,
                            pages: heroCards.length,
                          ),
                        ),
                      ),
                    ],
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
