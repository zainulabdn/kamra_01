import 'package:flutter/material.dart';

import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../debug/launch_flags.dart';
import '../../engine/engine.dart';
import '../../motion/haptics.dart';
import '../../motion/reveal.dart';
import '../../motion/sliver_scrub.dart';
import '../../store/catalog.dart';
import '../bag/bag_sheet.dart';
import '../focus_field/focus_field_section.dart';
import '../home/home_layout.dart';
import '../scene_layout.dart';
import 'buy_bar.dart';
import 'configurator.dart';
import 'lens_swap.dart';
import 'exploded_section.dart';
import 'exploded_view.dart';
import 'product_hero.dart';
import 'product_scene.dart';
import 'specs_section.dart';

/// Opens the product page. The page animates itself: its background and
/// text fade in while the camera glides from its place on the Home card.
class ProductRoute extends PageRoute<void> {
  ProductRoute({required this.card, this.fromHome = true, this.fitLens});

  /// Home card the page was opened from (0 camera, 1 lens, 2 X-ray).
  final int card;

  /// False when opened from anywhere but a Home card: there is no card for
  /// the camera to glide from, so it fades in.
  final bool fromHome;

  /// A lens to swap onto the camera as soon as the page has arrived (from
  /// a lens's "Fit to camera").
  final int? fitLens;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 700);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => ProductPage(
    card: card,
    transition: animation,
    fromHome: fromHome,
    fitLens: fitLens,
  );
}

/// The product page: one scroll view over a single 3D scene.
///
/// 1. 360 hero   2. exploded lens (scroll-scrubbed)   3. focus playground
/// 4. specs      and a bar pinned to the bottom with the price and the bag.
class ProductPage extends StatefulWidget {
  const ProductPage({
    super.key,
    required this.card,
    required this.transition,
    this.fromHome = true,
    this.fitLens,
  });

  final int card;
  final Animation<double> transition;
  final bool fromHome;
  final int? fitLens;

  /// Key of the repaint boundary around the 3D scene (used by tests).
  static const Key sceneKey = ValueKey('product-scene');

  @override
  State<ProductPage> createState() => ProductPageState();
}

class ProductPageState extends State<ProductPage>
    with TickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  final ProductSceneState _scene = ProductSceneState();
  final ScrubState _scrub = ScrubState();
  final GlobalKey _bagKey = GlobalKey(), _buyKey = GlobalKey();
  final GlobalKey _specsKey = GlobalKey(), _stackKey = GlobalKey();
  late final Animation<double> _contentFade = CurvedAnimation(
    parent: widget.transition,
    curve: const Interval(0.1, 0.8, curve: Curves.easeOut),
    reverseCurve: const Interval(0.2, 1, curve: Curves.easeIn),
  );
  // The add-to-bag button: into a tick, hold, and back.
  late final AnimationController _add = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late final Animation<double> _added = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 22,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 56),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 22,
    ),
  ]).animate(_add);
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  late final FlyingPointsPainter _fly = FlyingPointsPainter(_flight);
  late final AnimationController _specCount = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  // Finishes blend from one to the next.
  late final AnimationController _finish = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..addListener(_paintFinish);
  int _finishFrom = 0, _finishTo = 0;
  late final LensSwap _swap = LensSwap(_engine, this);
  late KamraEngine _engine;
  ExplodedView? _exploded;
  bool _jumped = false, _reduceMotion = false, _specCheck = false;

  @visibleForTesting
  ProductSceneState get scene => _scene;

  @visibleForTesting
  ScrollController get scroll => _scroll;

  @visibleForTesting
  ScrubState get scrub => _scrub;

  @visibleForTesting
  AnimationController get specCount => _specCount;

  @visibleForTesting
  LensSwap get swap => _swap;

  @override
  void initState() {
    super.initState();
    _scene.card = widget.card;
    widget.transition.addStatusListener(_onTransition);
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _engine = KamraScope.of(context);
    _exploded ??= ExplodedView(_engine);
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    // With reduced motion the camera fades in rather than gliding, and the
    // figures are simply there.
    if (widget.transition.status != AnimationStatus.reverse) {
      _scene.glide = widget.fromHome && widget.card != 1 && !_reduceMotion;
    }
    if (_reduceMotion) _specCount.value = 1;
    if (kShowConfig && !_jumped) {
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scroll.jumpTo(
          SceneLayout.productHeroHeight(MediaQuery.sizeOf(context)) - 140,
        ),
      );
    }
    if ((kScrubTo >= 0 || kFocusPreset.isNotEmpty || kShowSpecs) && !_jumped) {
      // Screenshot helpers: go straight to a point in the exploded scrub,
      // or to the focus playground just after it.
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final end = _scrub.start + _scrub.distance;
        _scroll.jumpTo(
          kShowSpecs
              ? _scroll.position.maxScrollExtent
              : kFocusPreset.isNotEmpty
              ? end + _scroll.position.viewportDimension
              : _scrub.start + _scrub.distance * kScrubTo,
        );
      });
    }
  }

  @override
  void dispose() {
    widget.transition.removeStatusListener(_onTransition);
    _scroll.dispose();
    _scrub.dispose();
    _add.dispose();
    _flight.dispose();
    _specCount.dispose();
    _finish.dispose();
    _swap.dispose();
    super.dispose();
  }

  void _onTransition(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      // Leaving. The camera can only glide home if it still looks like the
      // card it came from and is still at the top of the page.
      final xray = _engine.xray.value;
      final sameLook =
          widget.fromHome &&
          ((widget.card == 0 && xray < 0.5) ||
              (widget.card == 2 && xray > 0.5));
      final atTop = !_scroll.hasClients || _scroll.offset < 40;
      _scene.glide = sameLook && atTop && !_reduceMotion;
      if (_scene.glide) {
        // Land exactly as that card draws it.
        _engine.xray.value = widget.card == 2 ? 1 : 0;
      } else {
        _engine.heroOwner.value = KamraEngine.homeOwnsHero;
      }
    } else if (status == AnimationStatus.dismissed) {
      _engine.heroOwner.value = KamraEngine.homeOwnsHero;
    } else if (status == AnimationStatus.completed && widget.fitLens != null) {
      // Arrived from a lens's page: put that lens on, with the full swap.
      _setLens(widget.fitLens!);
    }
  }

  // The specification figures count up the first time they scroll into view.
  // Scroll notifications arrive before the new layout, so the check waits
  // for the end of the frame to see where the figures really are.
  void _onScroll() {
    if (_specCount.value > 0 || _specCount.isAnimating || _specCheck) return;
    _specCheck = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _specCheck = false;
      if (!mounted || _specCount.value > 0 || _specCount.isAnimating) return;
      final box = _specsKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top < MediaQuery.sizeOf(context).height * 0.7) _specCount.forward();
    });
  }

  void _paintFinish() => _engine.paintFinish(
    _finishFrom,
    _finishTo,
    Curves.easeInOut.transform(_finish.value),
  );

  void _setFinish(int index) {
    if (index == _engine.finish.value) return;
    Haptics.toggle();
    // A change mid-blend starts from where the last one was heading.
    if (_finish.isAnimating) _engine.paintFinish(_finishTo, _finishTo, 1);
    _finishFrom = _engine.finish.value;
    _finishTo = index;
    _engine.finish.value = index;
    if (_reduceMotion) {
      _engine.paintFinish(index, index, 1);
    } else {
      _finish.forward(from: 0);
    }
  }

  void _setLens(int index) {
    if (_swap.running || index == _engine.lens.value) return;
    _swap.start(index, animate: !_reduceMotion);
  }

  void _addToBag() {
    if (_add.isAnimating) return;
    Haptics.confirm();
    // The camera goes in as configured: its finish and its lens.
    void land() => _engine.bag.add(
      kCamera,
      finish: _engine.finish.value,
      lens: _engine.lens.value,
    );
    _add.forward(from: 0);
    if (_reduceMotion) {
      land();
      return;
    }
    // A few points fly from the button to the bag; the count goes up when
    // they get there.
    final stack = _stackKey.currentContext!.findRenderObject()! as RenderBox;
    Offset centreOf(GlobalKey key) {
      final box = key.currentContext!.findRenderObject()! as RenderBox;
      return stack.globalToLocal(
        box.localToGlobal(box.size.center(Offset.zero)),
      );
    }

    _fly
      ..from = centreOf(_buyKey) + const Offset(60, 0)
      ..to = centreOf(_bagKey);
    _flight.forward(from: 0).whenComplete(land);
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    final barSpace = BuyBar.height + inset.bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            key: _stackKey,
            fit: StackFit.expand,
            children: [
              // Background fades in over Home.
              FadeTransition(
                opacity: _contentFade,
                child: const ColoredBox(color: KColors.ink),
              ),
              // The camera, at full strength from the first frame.
              IgnorePointer(
                child: RepaintBoundary(
                  key: ProductPage.sceneKey,
                  child: CustomPaint(
                    painter: ProductScenePainter(
                      engine: _engine,
                      scroll: _scroll,
                      transition: widget.transition,
                      state: _scene,
                      scrub: _scrub,
                      exploded: _exploded!,
                      insetTop: inset.top,
                      bottomReserve:
                          inset.bottom +
                          HomeLayout.bottomReserve(
                            size.width,
                            MediaQuery.textScalerOf(context),
                          ),
                    ),
                  ),
                ),
              ),
              // Scrolling content, see-through where the camera shows.
              FadeTransition(
                opacity: _contentFade,
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: SceneLayout.productHeroHeight(size),
                        child: const ProductHero(),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KSpace.l,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Arrives as the page fades in over Home.
                            const DecodeText(
                              '01 / 360',
                              style: KType.label,
                              delay: Duration(milliseconds: 300),
                            ),
                            const SizedBox(height: KSpace.s),
                            const RevealText(
                              Brand.product,
                              style: KType.headline,
                              delay: Duration(milliseconds: 360),
                            ),
                            const SizedBox(height: KSpace.m),
                            RevealText(
                              'Turn it over. Every side is drawn as you '
                              'look at it.',
                              style: KType.body.copyWith(
                                color: KColors.paperDim,
                              ),
                              delay: const Duration(milliseconds: 480),
                            ),
                            const SizedBox(height: KSpace.l),
                            RevealOnSight(
                              delay: const Duration(milliseconds: 580),
                              distance: 24,
                              child: Configurator(
                                onFinish: _setFinish,
                                onLens: _setLens,
                              ),
                            ),
                            SizedBox(height: barSpace + KSpace.xl),
                          ],
                        ),
                      ),
                    ),
                    SliverScrub(
                      scrubDistance: size.height * ExplodedView.scrubScreens,
                      state: _scrub,
                      child: ExplodedSection(
                        progress: _scrub.progress,
                        bottomInset: BuyBar.height,
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: size.height,
                        child: const FocusFieldSection(
                          bottomInset: BuyBar.height,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SpecsSection(key: _specsKey, count: _specCount),
                    ),
                    SliverToBoxAdapter(child: SizedBox(height: barSpace)),
                  ],
                ),
              ),
              // A fade behind the top bar, so the page scrolling under it
              // never collides with the buttons.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: inset.top + 64,
                child: IgnorePointer(
                  child: FadeTransition(
                    opacity: _contentFade,
                    child: const DecoratedBox(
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
              ),
              // Top bar.
              Positioned(
                top: inset.top + KSpace.xs,
                left: KSpace.s,
                right: KSpace.l,
                child: FadeTransition(
                  opacity: _contentFade,
                  child: Row(
                    children: [
                      BackChevron(
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const Spacer(),
                      BagPill(
                        key: _bagKey,
                        onPressed: () => showBagSheet(context),
                      ),
                    ],
                  ),
                ),
              ),
              // Price and bag, pinned to the bottom.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FadeTransition(
                  opacity: _contentFade,
                  child: BuyBar(key: _buyKey, added: _added, onAdd: _addToBag),
                ),
              ),
              // The points that fly to the bag.
              IgnorePointer(child: CustomPaint(painter: _fly)),
            ],
          ),
        );
      },
    );
  }
}
