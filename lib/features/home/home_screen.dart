import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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
import '../../motion/reveal.dart';
import '../../store/catalog.dart';
import '../../engine/camera_model.dart';
import '../bag/bag_sheet.dart';
import '../boot/boot_sequence.dart';
import '../how/how_screen.dart';
import '../menu/menu_screen.dart';
import '../product/product_page.dart';
import '../shoot/shoot_screen.dart';
import '../roll/roll_screen.dart';
import '../shop/item_page.dart';
import '../shop/shop_screen.dart';
import '../../store/shot.dart';
import 'hero_cards.dart';
import 'home_layout.dart';
import 'home_scene.dart';

/// Home: three hero cards in a pager, each with a live 3D product.
///
/// Everything that moves while you swipe is painted from the pager position
/// (a Listenable): the 3D scene, the parallax text, the LCD counter and the
/// progress line. No widget is rebuilt. The card text also arrives: when
/// Home first appears, and again each time a card comes to rest, the label
/// types itself out and the headline and copy rise line by line, following
/// the finger in both directions.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// Key of the repaint boundary around the 3D scene (used by tests).
  static const Key sceneKey = ValueKey('home-scene');
  static const Key pagerKey = ValueKey('home-pager');

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final ScrollController _pager = ScrollController();
  final ValueNotifier<double> _page = ValueNotifier(0);
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _width = 1;
  bool _reduceMotion = false;

  // Plays once, when Home first appears after the boot.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final Listenable _textDriver = Listenable.merge([_page, _intro]);
  bool _introStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_introStarted) {
      _introStarted = true;
      if (_reduceMotion) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    }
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
    if (kOpenScreen.isNotEmpty || kStartShots > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openForScreenshot());
    }
    if (kStartCard != 0 || kOpenProduct || kOpenBag > 0) {
      // Screenshot helpers: jump to a card, open the product page, or fill
      // the bag and open it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pager.jumpTo(_width * kStartCard);
        if (kOpenProduct) _explore(kStartCard);
        if (kOpenBag > 0) {
          // A spread of lines: cameras in each finish, then accessories.
          final bag = KamraScope.of(context).bag;
          for (var i = 0; i < kOpenBag; i++) {
            if (i < 3) {
              bag.add(kCamera, finish: i, lens: (kKitLens + i) % 3);
            } else {
              bag.add(kAccessories[(i - 3) % kAccessories.length]);
            }
          }
          showBagSheet(context);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _intro.dispose();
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

  /// Screenshot helper (see KAMRA_OPEN and KAMRA_SHOTS).
  void _openForScreenshot() {
    final engine = KamraScope.of(context);
    for (var i = 0; i < kStartShots; i++) {
      engine.roll.take(
        ShotSettings(
          lens: i % 3,
          fNumber: math.max(
            kLenses[i % 3].fNumber,
            const <double>[1.4, 2.8, 2.4, 8, 2, 4][i % 6],
          ),
          shutter: const <double>[
            1 / 125,
            1 / 30,
            1 / 60,
            1,
            1 / 15,
            1 / 4,
          ][i % 6],
          iso: const [3200, 3200, 1600, 400, 6400, 800][i % 6],
          focus: const <double>[1.3, 4, 10, 9, 2.2, 40][i % 6],
          panX: const [0.0, -0.18, 0.12, 0.0, 0.2, -0.3][i % 6],
          panY: const [0.0, 0.05, 0.02, 0.0, -0.05, 0.1][i % 6],
          look: const [0, 0, 2, 0, 1, 0][i % 6],
          time: 3.0 + i * 1.7,
          seed: i,
        ),
      );
    }
    final navigator = Navigator.of(context);
    switch (kOpenScreen) {
      case 'shoot':
        navigator.push(ShootRoute());
      case 'roll':
        navigator.push(RollRoute());
      case 'how':
        navigator.push(HowRoute());
      case 'shop':
        navigator.push(ShopRoute());
      case 'menu':
        navigator.push(MenuRoute());
      default:
        if (kOpenScreen.startsWith('item:')) {
          navigator.push(ItemRoute(itemById(kOpenScreen.substring(5))));
        }
    }
  }

  void _explore(int card) {
    switch (heroCards[card].kind) {
      case CardKind.shoot:
        Navigator.of(context).push(ShootRoute());
        return;
      case CardKind.shop:
        Navigator.of(context).push(ShopRoute());
        return;
      case CardKind.pipeline:
        Navigator.of(context).push(HowRoute());
        return;
      case CardKind.product:
        break;
    }
    final engine = KamraScope.of(context);
    // Cards 0 and 2 hand their product over so it can glide; the lens card
    // has no counterpart on the product page and simply cross-fades.
    engine.xray.value = card == 2 ? 1 : 0;
    if (card != 1) engine.heroOwner.value = KamraEngine.productOwnsHero;
    Navigator.of(context).push(ProductRoute(card: card));
  }

  /// How far one layer of [card]'s text has arrived. It rises over the
  /// [near] part of the card's approach (0 = a page away, 1 = at rest) and
  /// the [intro] part of the intro, and both have to agree. Read while
  /// painting, so following the pager rebuilds nothing.
  ValueListenable<double> _arrival(
    int card,
    (double, double) near,
    (double, double) intro,
  ) => Derived(_textDriver, () {
    // With reduced motion the words stay put; only the parallax moves.
    if (_reduceMotion) return 1;
    final closeness = 1 - (_page.value - card).abs();
    return math.min(
      span(closeness, near.$1, near.$2),
      span(_intro.value, intro.$1, intro.$2),
    );
  });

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
                      child: Decode(
                        progress: _arrival(i, (0.4, 0.85), (0, 0.45)),
                        child: Text(heroCards[i].label, style: KType.label),
                      ),
                    ),
                    IgnorePointer(
                      child: LineReveal(
                        progress: _arrival(i, (0.45, 0.95), (0.08, 0.7)),
                        child: Text(
                          heroCards[i].headline,
                          style: KType.headline,
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: LineReveal(
                        progress: _arrival(i, (0.55, 1), (0.22, 0.86)),
                        stagger: 0.2,
                        child: Text(
                          heroCards[i].copy,
                          style: HomeLayout.copyStyle,
                        ),
                      ),
                    ),
                    Rise(
                      progress: _arrival(i, (0.6, 1), (0.36, 1)),
                      distance: 16,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          KPill(
                            key: ValueKey('explore-$i'),
                            label: heroCards[i].cta,
                            semanticsLabel:
                                '${heroCards[i].cta}, '
                                '${heroCards[i].label.substring(5)}',
                            onPressed: () => _explore(i),
                          ),
                          if (heroCards[i].kind == CardKind.product) ...[
                            const SizedBox(width: KSpace.m),
                            IgnorePointer(
                              child: Text(kPrice, style: KType.mono),
                            ),
                          ],
                        ],
                      ),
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
                    const MenuPill(),
                    const SizedBox(width: KSpace.s),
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
