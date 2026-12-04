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
      ..addListener(_onXray);
    _dots.value = 1 - engine.xray.value;
    _setAngle();
    _restAngle.value = _angle.value.round();
    if (kOpenHotspot >= 0) {
      _open.value = kOpenHotspot;
      _label.value = 1;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _xray.dispose();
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

  void _onXray() {
    final x = Curves.easeInOut.transform(_xray.value);
    _engine!.xray.value = x;
    _dots.value = 1 - x;
  }

  void _setXray(bool on) {
    if (on == _xray.value > 0.5 && !_xray.isAnimating) return;
    Haptics.toggle();
    if (on) {
      _open.value = -1;
      _xray.forward();
    } else {
      _xray.reverse();
    }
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
                _spinning = true;
                _spin.begin();
              },
              onHorizontalDragUpdate: (d) {
                _spin.drag(d.primaryDelta! * radiansPerPixel, 0);
                _apply();
              },
              onHorizontalDragEnd: (d) {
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
          ),
          children: [
            for (var i = 0; i < hotspots.length; i++) ...[
              HotspotDot(
                key: ValueKey('hotspot-$i'),
                hotspot: hotspots[i],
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
        // Solid / X-ray.
        Positioned(
          right: KSpace.l,
          bottom: KSpace.m,
          child: SegmentedToggle(
            left: 'SOLID',
            right: 'X-RAY',
            value: engine.xray,
            semanticsLabel: 'X-ray view',
            onChanged: _setXray,
          ),
        ),
      ],
    );
  }
}
