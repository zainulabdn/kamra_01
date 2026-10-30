import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/lcd_text.dart';
import '../../app/scope.dart';
import '../../app/segmented.dart';
import '../../app/tokens.dart';
import '../../debug/launch_flags.dart';
import '../../engine/engine.dart';
import '../../engine/lcd.dart';
import '../../motion/haptics.dart';
import '../../motion/inertia.dart';
import 'hotspots.dart';

/// The 360 section at the top of the product page: drag to spin the camera
/// with inertia and haptic detents, read the angle on the LCD, tap a hotspot,
/// or switch between the solid camera and its point cloud.
///
/// The camera itself is drawn by the page's scene painter behind this
/// widget; this widget only changes the shared pose.
class ProductHero extends StatefulWidget {
  const ProductHero({super.key});

  static const Key spinKey = ValueKey('hero-spin');

  @override
  State<ProductHero> createState() => ProductHeroState();
}

class ProductHeroState extends State<ProductHero>
    with TickerProviderStateMixin {
  late final Spin _spin = Spin(onDetent: Haptics.tick);
  late final Ticker _ticker = createTicker(_onTick);
  late final AnimationController _xray = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final AnimationController _wire = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  /// Where the SOLID / X-RAY / WIRE highlight is: 0, 1 or 2, sliding
  /// between them while a change animates.
  final ValueNotifier<double> _mode = ValueNotifier(0);
  late final AnimationController _label = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  final ValueNotifier<int> _open = ValueNotifier(-1);
  final ValueNotifier<double> _angle = ValueNotifier(0);
  final ValueNotifier<double> _dots = ValueNotifier(1);
  final ValueNotifier<int> _restAngle = ValueNotifier(0);
  KamraEngine? _engine;
  Duration _last = Duration.zero;
  bool _spinning = false;

  /// Radians of yaw per logical pixel dragged: a full-width swipe is about
  /// 200 degrees.
  static const double radiansPerPixel = 0.0087;
  static const double _pitchPerPixel = 0.006;

  @visibleForTesting
  Spin get spin => _spin;

  @visibleForTesting
  ValueNotifier<int> get openHotspot => _open;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_engine != null) return;
    final engine = _engine = KamraScope.of(context);
    // Carry on from the pose Home left the camera in.
    _spin
      ..yaw = engine.hero.yaw
      ..pitch = engine.hero.pitch;
    _xray
      ..value = engine.xray.value
      ..addListener(_onMode);
    _wire
      ..value = engine.wire.value
      ..addListener(_onMode);
    engine.swapping.addListener(_onMode);
    _onMode();
    _setAngle();
    _restAngle.value = _angle.value.round();
    if (kOpenHotspot >= 0) {
      _open.value = kOpenHotspot;
      _label.value = 1;
    }
    if (kStartView == 1) _xray.value = 1;
    if (kStartView == 2) _wire.value = 1;
  }

  @override
  void dispose() {
    _engine?.swapping.removeListener(_onMode);
    _ticker.dispose();
    _xray.dispose();
    _wire.dispose();
    _mode.dispose();
    _label.dispose();
    _open.dispose();
    _angle.dispose();
    _dots.dispose();
    _restAngle.dispose();
    super.dispose();
  }

  void _setAngle() {
    final degrees = _spin.yaw * 180 / math.pi % 360;
    _angle.value = degrees < 0 ? degrees + 360 : degrees;
  }

  void _apply() {
    _engine!.hero
      ..yaw = _spin.yaw
      ..pitch = _spin.pitch
      ..markChanged();
    _setAngle();
  }

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    final moving = _spin.tick(dt);
    _apply();
    if (!moving) {
      _ticker.stop();
      // Only now, at rest, does the screen-reader value change.
      _restAngle.value = _angle.value.round() % 360;
    }
  }

  void _onMode() {
    final x = Curves.easeInOut.transform(_xray.value);
    final w = Curves.easeInOut.transform(_wire.value);
    _engine!
      ..xray.value = x
      ..wire.value = w;
    _mode.value = x + 2 * w;
    // Hotspots belong to the solid camera at rest: not to the points, the
    // lines, or a lens on its way off.
    _dots.value = _engine!.swapping.value ? 0 : 1 - (x > w ? x : w);
  }

  /// 0 = solid, 1 = X-ray (points), 2 = wireframe.
  void _setMode(int mode) {
    final target = mode.toDouble();
    if ((_mode.value - target).abs() < 0.01 &&
        !_xray.isAnimating &&
        !_wire.isAnimating) {
      return;
    }
    if (_engine!.swapping.value) return;
    Haptics.toggle();
    if (mode != 0) _open.value = -1;
    mode == 1 ? _xray.forward() : _xray.reverse();
    mode == 2 ? _wire.forward() : _wire.reverse();
  }

  void _toggleHotspot(int i) {
    Haptics.toggle();
    if (_open.value == i) {
      _open.value = -1;
    } else {
      _open.value = i;
      _label.forward(from: 0);
    }
  }

  void _nudge(int steps) {
    _spin.nudge(steps);
    _run();
  }

  static void _formatAngle(LcdBuffer b, double degrees) => b
    ..addInt(degrees.round() % 360, minDigits: 3)
    ..add(Lcd.degree);

  @override
  Widget build(BuildContext context) {
    final engine = _engine!;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The spin surface. Horizontal drags turn the camera; vertical drags
        // fall through to the page scroll. Once a horizontal drag has
        // started, vertical movement of the same finger tilts the camera.
        ValueListenableBuilder<int>(
          valueListenable: _restAngle,
          builder: (context, degrees, child) => Semantics(
            label: '${Brand.product}, 360 degree view',
            value: '$degrees degrees',
            increasedValue: '${(degrees + 30) % 360} degrees',
            decreasedValue: '${(degrees + 330) % 360} degrees',
            slider: true,
            onIncrease: () => _nudge(1),
            onDecrease: () => _nudge(-1),
            child: child,
          ),
          child: Listener(
            onPointerMove: (event) {
              if (!_spinning) return;
              _spin.drag(0, event.delta.dy * _pitchPerPixel);
              _apply();
            },
            child: GestureDetector(
              key: ProductHero.spinKey,
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) {
                // While a lens is being swapped the camera is not yours.
                if (engine.swapping.value) return;
                // Pick up wherever something else (a lens swap) left it.
                if (!_ticker.isActive) {
                  _spin
                    ..yaw = engine.hero.yaw
                    ..pitch = engine.hero.pitch;
                }
                _spinning = true;
                _spin.begin();
              },
              onHorizontalDragUpdate: (d) {
                if (!_spinning) return;
                _spin.drag(d.primaryDelta! * radiansPerPixel, 0);
                _apply();
              },
              onHorizontalDragEnd: (d) {
                if (!_spinning) return;
                _spinning = false;
                // With reduced motion it does not coast: it stops where the
                // finger left it and settles into the nearest detent.
                _spin.release(
                  MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : d.primaryVelocity! * radiansPerPixel,
                );
                _run();
              },
              onHorizontalDragCancel: () {
                if (!_spinning) return;
                _spinning = false;
                _spin.release(0);
                _run();
              },
            ),
          ),
        ),
        // Hotspots, glued to the model by a Flow delegate.
        Flow(
          delegate: HotspotFlowDelegate(
            pose: engine.hero,
            open: _open,
            reveal: _label,
            visibility: _dots,
            lens: engine.lens,
          ),
          children: [
            for (var i = 0; i < hotspots.length; i++) ...[
              HotspotDot(
                key: ValueKey('hotspot-$i'),
                hotspot: hotspots[i],
                index: i,
                onTap: () => _toggleHotspot(i),
              ),
              HotspotLabel(
                key: ValueKey('hotspot-label-$i'),
                hotspot: hotspots[i],
              ),
            ],
          ],
        ),
        // Angle readout.
        Positioned(
          left: KSpace.l,
          bottom: KSpace.m,
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LcdValue(
                  key: const ValueKey('angle'),
                  value: _angle,
                  format: _formatAngle,
                  cells: 4,
                  height: 24,
                ),
                const SizedBox(height: KSpace.s),
                const Text('DRAG TO ROTATE', style: KType.label),
              ],
            ),
          ),
        ),
        // Solid / X-ray / wireframe.
        Positioned(
          right: KSpace.l,
          bottom: KSpace.m,
          child: SegmentedToggle(
            labels: const ['SOLID', 'X-RAY', 'WIRE'],
            value: _mode,
            onChanged: _setMode,
          ),
        ),
      ],
    );
  }
}
