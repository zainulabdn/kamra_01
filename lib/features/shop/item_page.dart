import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';
import '../../motion/haptics.dart';
import '../../motion/inertia.dart';
import '../../motion/reveal.dart';
import '../../store/catalog.dart';
import '../bag/bag_sheet.dart';
import '../product/product_page.dart';

/// Opens the page of one lens or accessory.
class ItemRoute extends PageRouteBuilder<void> {
  ItemRoute(this.item)
    : super(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondary) => ItemPage(item: item),
        transitionsBuilder: riseTransition,
      );

  final Item item;
}

class _Repaint extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// A lens or an accessory: turn it with a finger (it has weight and clicks
/// into detents like the camera), read about it, put it in the bag. A lens
/// can also go straight onto the camera.
class ItemPage extends StatefulWidget {
  const ItemPage({super.key, required this.item});

  final Item item;

  static const Key spinKey = ValueKey('item-spin');

  @override
  State<ItemPage> createState() => ItemPageState();
}

class ItemPageState extends State<ItemPage>
    with SingleTickerProviderStateMixin {
  late final Spin _spin = Spin(onDetent: Haptics.tick)
    ..yaw = -35 * degrees
    ..pitch = 14 * degrees;
  late final Ticker _ticker = createTicker(_onTick);
  final _Repaint _pose = _Repaint();
  final ScrollController _scroll = ScrollController();
  Duration _last = Duration.zero;
  bool _added = false;
  Timer? _addedTimer;

  @visibleForTesting
  Spin get spin => _spin;

  @override
  void dispose() {
    _ticker.dispose();
    _pose.dispose();
    _scroll.dispose();
    _addedTimer?.cancel();
    super.dispose();
  }

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    if (!_spin.tick(dt)) _ticker.stop();
    _pose.fire();
  }

  void _add() {
    final engine = KamraScope.of(context);
    engine.bag.add(widget.item);
    Haptics.confirm();
    setState(() => _added = true);
    _addedTimer?.cancel();
    _addedTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _added = false);
    });
  }

  void _fit() {
    Haptics.toggle();
    Navigator.of(
      context,
    ).push(ProductRoute(card: 1, fromHome: false, fitLens: widget.item.lens));
  }

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    final item = widget.item;
    final inset = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final heroHeight = size.height * 0.46;
    return Material(
      color: KColors.ink,
      child: Stack(
        children: [
          CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: heroHeight,
                  child: Semantics(
                    label: '${item.name}, 360 degree view. Drag to turn it.',
                    child: GestureDetector(
                      key: ItemPage.spinKey,
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => _spin.begin(),
                      onHorizontalDragUpdate: (d) {
                        _spin.drag(d.primaryDelta! * 0.0087, 0);
                        _pose.fire();
                      },
                      onHorizontalDragEnd: (d) {
                        _spin.release(
                          MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : d.primaryVelocity! * 0.0087,
                        );
                        _run();
                      },
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _HeroPainter(
                          engine,
                          item,
                          _spin,
                          Listenable.merge([_pose, _scroll]),
                          _scroll,
                          inset.top,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    KSpace.l,
                    0,
                    KSpace.l,
                    inset.bottom + KSpace.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DecodeText(
                        item.kind == ItemKind.lens ? 'LENS' : 'ACCESSORY',
                        style: KType.label,
                        delay: const Duration(milliseconds: 160),
                      ),
                      const SizedBox(height: KSpace.s),
                      RevealText(
                        item.name,
                        style: KType.headline,
                        delay: const Duration(milliseconds: 220),
                      ),
                      const SizedBox(height: KSpace.xs),
                      DecodeText(
                        item.tagline.toUpperCase(),
                        style: KType.label,
                        delay: const Duration(milliseconds: 340),
                      ),
                      const SizedBox(height: KSpace.m),
                      DecodeText(
                        formatPrice(item.price),
                        textKey: const ValueKey('item-price'),
                        style: KType.mono.copyWith(fontSize: 18),
                        delay: const Duration(milliseconds: 420),
                      ),
                      const SizedBox(height: KSpace.m),
                      RevealText(
                        item.copy,
                        style: KType.body.copyWith(color: KColors.paperDim),
                        delay: const Duration(milliseconds: 480),
                        duration: const Duration(milliseconds: 900),
                        stagger: 0.12,
                      ),
                      const SizedBox(height: KSpace.l),
                      // Each row slides up as its rule is drawn across.
                      for (var i = 0; i < item.specs.length; i++)
                        RevealOnSight(
                          delay: Duration(milliseconds: 560 + 70 * i),
                          distance: 14,
                          rule: KColors.hairline,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              top: KSpace.s,
                              bottom: KSpace.s + KSpace.hairline,
                            ),
                            child: Row(
                              children: [
                                Text(item.specs[i].$1, style: KType.label),
                                const Spacer(),
                                Text(item.specs[i].$2, style: KType.mono),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: KSpace.l),
                      RevealOnSight(
                        delay: const Duration(milliseconds: 760),
                        distance: 20,
                        child: Row(
                          children: [
                            KPill(
                              key: const ValueKey('item-add'),
                              label: _added ? 'Added' : 'Add to bag',
                              onPressed: _add,
                            ),
                            if (item.kind == ItemKind.lens) ...[
                              const SizedBox(width: KSpace.s),
                              KPill(
                                key: const ValueKey('item-fit'),
                                label: 'Fit to camera',
                                primary: false,
                                onPressed: _fit,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: KSpace.l),
                      RevealText(
                        Brand.notice,
                        style: KType.body.copyWith(
                          fontSize: 14,
                          color: KColors.paperDim,
                        ),
                        delay: const Duration(milliseconds: 840),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: inset.top + KSpace.xs,
            left: KSpace.s,
            right: KSpace.l,
            child: Row(
              children: [
                BackChevron(onPressed: () => Navigator.of(context).maybePop()),
                const Spacer(),
                BagPill(onPressed: () => showBagSheet(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPainter extends CustomPainter {
  _HeroPainter(
    this.engine,
    this.item,
    this.spin,
    Listenable repaint,
    this.scroll,
    this.top,
  ) : super(repaint: repaint);

  final KamraEngine engine;
  final Item item;
  final Spin spin;
  final ScrollController scroll;

  /// The safe area at the top, kept clear for the bar.
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    // Scrolling up, the item lags behind the page and shrinks into the
    // space left above the text, so it seems further away than the words.
    final scrolled = scroll.hasClients ? math.max(0.0, scroll.offset) : 0.0;
    final room = size.height - top - 40;
    final lag = math.min(scrolled * 0.5, room * 0.6);
    final rect = Rect.fromLTRB(0, top + 40 + lag, size.width, size.height);
    engine.art.paint(
      canvas,
      rect,
      item,
      yaw: spin.yaw,
      pitch: spin.pitch,
      fill: 0.82,
    );
  }

  @override
  bool shouldRepaint(_HeroPainter old) =>
      old.item != item ||
      old.engine != engine ||
      old.spin != spin ||
      old.scroll != scroll ||
      old.top != top;
}
