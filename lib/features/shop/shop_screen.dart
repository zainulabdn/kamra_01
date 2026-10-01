import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/engine.dart';
import '../../engine/math3d.dart';
import '../../motion/reveal.dart';
import '../../store/catalog.dart';
import '../bag/bag_sheet.dart';
import '../product/product_page.dart';
import 'item_page.dart';

/// Opens the shop.
class ShopRoute extends PageRouteBuilder<void> {
  ShopRoute()
    : super(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (context, animation, secondary) => const ShopScreen(),
        transitionsBuilder: riseTransition,
      );
}

/// Everything the store sells, each one turning slowly in its tile. Every
/// tile is drawn live by the same renderers as the camera.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (!still && !_ticker.isActive) _ticker.start();
    if (still && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    _time.value += dt;
  }

  void _open(Item item) {
    if (item.kind == ItemKind.camera) {
      Navigator.of(context).push(ProductRoute(card: 1, fromHome: false));
    } else {
      Navigator.of(context).push(ItemRoute(item));
    }
  }

  @override
  Widget build(BuildContext context) {
    final engine = KamraScope.of(context);
    final inset = MediaQuery.paddingOf(context);
    return Material(
      color: KColors.ink,
      child: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    KSpace.l,
                    inset.top + 72,
                    KSpace.l,
                    KSpace.l,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const DecodeText(
                        'LENSES & MORE',
                        style: KType.label,
                        delay: Duration(milliseconds: 120),
                      ),
                      const SizedBox(height: KSpace.s),
                      const RevealText(
                        'Three lenses,\none mount.',
                        style: KType.headline,
                        delay: Duration(milliseconds: 180),
                      ),
                      const SizedBox(height: KSpace.s),
                      RevealText(
                        'Each one is turning in real time. Tap one to pick '
                        'it up.',
                        style: KType.body.copyWith(color: KColors.paperDim),
                        delay: const Duration(milliseconds: 320),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  KSpace.l,
                  0,
                  KSpace.l,
                  inset.bottom + KSpace.xl,
                ),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: KSpace.m,
                    crossAxisSpacing: KSpace.m,
                    childAspectRatio: 0.74,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    // The first rows cascade in after the heading; the rest
                    // rise as they scroll into view, left then right.
                    (context, i) => RevealOnSight(
                      delay: Duration(
                        milliseconds: i < 4 ? 380 + 90 * i : 90 * (i % 2),
                      ),
                      distance: 40,
                      grow: 0.05,
                      child: _Tile(
                        item: kShopItems[i],
                        index: i,
                        engine: engine,
                        time: _time,
                        onTap: () => _open(kShopItems[i]),
                      ),
                    ),
                    childCount: kShopItems.length,
                  ),
                ),
              ),
            ],
          ),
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
                BagPill(onPressed: () => showBagSheet(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.item,
    required this.index,
    required this.engine,
    required this.time,
    required this.onTap,
  });

  final Item item;
  final int index;
  final KamraEngine engine;
  final ValueNotifier<double> time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = item.kind == ItemKind.camera
        ? 'FROM ${formatPrice(item.price)}'
        : formatPrice(item.price);
    return Semantics(
      button: true,
      label: '${item.name}, ${item.tagline}, $price',
      excludeSemantics: true,
      child: PressScale(
        depth: 0.03,
        child: GestureDetector(
          key: ValueKey('shop-${item.id}'),
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: KColors.hairline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(KSpace.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _ItemPainter(engine, item, time, index),
                      ),
                    ),
                  ),
                  const SizedBox(height: KSpace.s),
                  Text(
                    item.name,
                    style: KType.headline.copyWith(fontSize: 21),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    item.tagline.toUpperCase(),
                    style: KType.label.copyWith(fontSize: 9),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: KSpace.xs),
                  Text(price, style: KType.mono.copyWith(fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemPainter extends CustomPainter {
  _ItemPainter(this.engine, this.item, this.time, this.index)
    : super(repaint: time);

  final KamraEngine engine;
  final Item item;
  final ValueNotifier<double> time;
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    // Each one turns at its own pace, so the grid never moves in step.
    final t = time.value * (0.32 + 0.05 * (index % 3));
    engine.art.paint(
      canvas,
      Offset.zero & size,
      item,
      yaw: (-30 + 360 * ((t / (2 * math.pi)) % 1) + index * 40) * degrees,
      pitch: 14 * degrees,
      fill: item.kind == ItemKind.camera ? 0.95 : 0.78,
    );
  }

  @override
  bool shouldRepaint(_ItemPainter old) =>
      old.item != item || old.engine != engine || old.time != time;
}
