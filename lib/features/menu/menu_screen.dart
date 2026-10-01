import 'package:flutter/material.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../motion/reveal.dart';
import '../../store/catalog.dart';
import '../../store/roll.dart';
import '../bag/bag_sheet.dart';
import '../how/how_screen.dart';
import '../product/product_page.dart';
import '../roll/roll_screen.dart';
import '../shoot/shoot_screen.dart';
import '../shop/shop_screen.dart';

/// Opens the index of every part of the app.
class MenuRoute extends PageRouteBuilder<void> {
  MenuRoute()
    : super(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondary) =>
            MenuScreen(animation: animation),
        transitionsBuilder: (context, animation, secondary, child) =>
            FadeTransition(opacity: animation, child: child),
      );
}

/// One line of the index.
class _Entry {
  const _Entry(this.key, this.title, this.detail, this.open);

  final String key, title;
  final String Function(BuildContext context) detail;
  final Route<void> Function() open;
}

final List<_Entry> _entries = [
  _Entry(
    'camera',
    'Camera',
    (_) =>
        'KAMRA 01 · FROM ${formatPrice(cameraPrice(0) < cameraPrice(1) ? cameraPrice(0) : cameraPrice(1))}',
    () => ProductRoute(card: 1, fromHome: false),
  ),
  _Entry(
    'shop',
    'Lenses & more',
    (_) => '${kLensItems.length} LENSES · ${kAccessories.length} ACCESSORIES',
    ShopRoute.new,
  ),
  _Entry('shoot', 'Shoot', (_) => 'A NIGHT STREET · 36 FRAMES', ShootRoute.new),
  _Entry('roll', 'Roll', (context) {
    final n = KamraScope.of(context).roll.count;
    return '${n.toString().padLeft(2, '0')} / ${Roll.length} FRAMES';
  }, RollRoute.new),
  _Entry(
    'how',
    'How it is made',
    (_) => 'THE PIPELINE, PASS BY PASS',
    HowRoute.new,
  ),
];

/// Every section, large, with a line about each. The rows arrive one after
/// another: each title rises through its slot, its line types itself out
/// and the rule under it is drawn across. Closing plays it backwards. With
/// reduced motion they are simply there.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key, required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return Material(
      color: KColors.ink,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          KSpace.l,
          inset.top + KSpace.xs,
          KSpace.l,
          inset.bottom + KSpace.l,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _CloseButton(onTap: () => Navigator.of(context).maybePop()),
                const Spacer(),
                BagPill(onPressed: () => showBagSheet(context)),
              ],
            ),
            const SizedBox(height: KSpace.l),
            Decode(
              progress: still
                  ? kAlwaysCompleteAnimation
                  : animation.drive(CurveTween(curve: const Interval(0, 0.6))),
              child: const Text('INDEX', style: KType.label),
            ),
            const SizedBox(height: KSpace.s),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < _entries.length; i++)
                    _Row(
                      index: i,
                      entry: _entries[i],
                      reveal: still
                          ? kAlwaysCompleteAnimation
                          : animation.drive(
                              CurveTween(
                                curve: Interval(
                                  0.12 + i * 0.1,
                                  (0.62 + i * 0.1).clamp(0, 1),
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            ),
            Text(
              Brand.notice,
              style: KType.body.copyWith(fontSize: 14, color: KColors.paperDim),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.index, required this.entry, required this.reveal});

  final int index;
  final _Entry entry;
  final Animation<double> reveal;

  @override
  Widget build(BuildContext context) {
    // The line under the title types in a beat after the title rises.
    final detail = Derived(reveal, () => span(reveal.value, 0.25, 1));
    return Rise(
      progress: reveal,
      distance: 18,
      child: Semantics(
        button: true,
        label: '${entry.title}. ${entry.detail(context).toLowerCase()}',
        excludeSemantics: true,
        child: PressScale(
          depth: 0.02,
          child: GestureDetector(
            key: ValueKey('menu-${entry.key}'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final navigator = Navigator.of(context);
              navigator
                ..pop()
                ..push(entry.open());
            },
            child: CustomPaint(
              foregroundPainter: RulePainter(reveal, KColors.hairline),
              child: Padding(
                padding: const EdgeInsets.only(
                  top: KSpace.m,
                  bottom: KSpace.m + KSpace.hairline,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: LcdText(
                        '0${index + 1}',
                        height: 13,
                        color: KColors.amber,
                      ),
                    ),
                    const SizedBox(width: KSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LineReveal(
                            progress: reveal,
                            child: Text(
                              entry.title,
                              style: KType.headline.copyWith(fontSize: 38),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Decode(
                            progress: detail,
                            child: Text(
                              entry.detail(context),
                              style: KType.label,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Close menu',
      child: GestureDetector(
        key: const ValueKey('menu-close'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: CustomPaint(painter: _CrossPainter()),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = KColors.paper
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    canvas
      ..drawLine(c + const Offset(-8, -8), c + const Offset(8, 8), p)
      ..drawLine(c + const Offset(8, -8), c + const Offset(-8, 8), p);
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => false;
}

/// The menu button in a top bar: two lines and the word MENU.
class MenuPill extends StatelessWidget {
  const MenuPill({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Menu',
      excludeSemantics: true,
      child: PressScale(
        child: GestureDetector(
          key: const ValueKey('menu-pill'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).push(MenuRoute()),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: KSpace.m),
            decoration: const ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: KColors.hairline)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CustomPaint(size: Size(14, 10), painter: _LinesPainter()),
                const SizedBox(width: KSpace.s),
                Text('MENU', style: KType.label.copyWith(color: KColors.paper)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = KColors.paper;
    canvas
      ..drawRect(Rect.fromLTWH(0, 2, size.width, 1.5), p)
      ..drawRect(Rect.fromLTWH(0, size.height - 3.5, size.width * 0.6, 1.5), p);
  }

  @override
  bool shouldRepaint(_LinesPainter oldDelegate) => false;
}
