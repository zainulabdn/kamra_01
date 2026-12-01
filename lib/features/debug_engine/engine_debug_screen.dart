import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../app/wordmark.dart';
import '../../debug/launch_flags.dart';
import '../../engine/math3d.dart';
import '../../engine/renderer.dart';
import '../../engine/scene_view.dart';

/// The engine test bench: the camera turning on its own.
/// Drag to rotate by hand, double-tap to explode and reassemble.
class EngineDebugScreen extends StatefulWidget {
  const EngineDebugScreen({
    super.key,
    this.initialYaw = 0,
    this.initialPitch = 10 * degrees,
  });

  final double initialYaw, initialPitch;

  /// Key of the repaint boundary around the 3D scene (used by tests).
  static const Key sceneKey = ValueKey('engine-debug-scene');

  @override
  State<EngineDebugScreen> createState() => EngineDebugScreenState();
}

class EngineDebugScreenState extends State<EngineDebugScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final ScenePose _pose = ScenePose()
    ..yaw = widget.initialYaw
    ..pitch = widget.initialPitch;
  late final Ticker _ticker;

  @visibleForTesting
  ScenePose get pose => _pose;

  @visibleForTesting
  SceneRenderer get renderer => KamraScope.of(context).renderer;

  /// How many times this screen has been built. Frames must not add to it.
  @visibleForTesting
  int buildCount = 0;

  Duration _last = Duration.zero;
  bool _dragging = false;
  double _explodeTarget = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    if (kFixedPose.isNotEmpty) {
      final v = kFixedPose.split(',').map(double.parse).toList();
      _pose
        ..yaw = v[0] * degrees
        ..pitch = v[1] * degrees
        ..explode = v.length > 2 ? v[2] : 0;
    } else {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _pose.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kFixedPose.isNotEmpty) return;
    if (state == AppLifecycleState.resumed) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    if (!_dragging) _pose.yaw += dt * 0.6;
    _pose.explode += (_explodeTarget - _pose.explode) * (1 - math.exp(-dt * 5));
    _pose.markChanged();
  }

  void _onPanUpdate(DragUpdateDetails d) {
    _pose
      ..yaw += d.delta.dx * 0.01
      ..pitch = clampDouble(
        _pose.pitch + d.delta.dy * 0.01,
        -40 * degrees,
        40 * degrees,
      )
      ..markChanged();
  }

  @override
  Widget build(BuildContext context) {
    buildCount++;
    final engine = KamraScope.of(context);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _dragging = true,
            onPanUpdate: _onPanUpdate,
            onPanEnd: (_) => _dragging = false,
            onPanCancel: () => _dragging = false,
            onDoubleTap: () => _explodeTarget = _explodeTarget == 0 ? 1 : 0,
            child: RepaintBoundary(
              key: EngineDebugScreen.sceneKey,
              child: CustomPaint(
                painter: ScenePainter(
                  renderer: engine.renderer,
                  pose: _pose,
                  centerY: 0.46,
                ),
              ),
            ),
          ),
          // Lettering fades in once, after the boot hands over.
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            builder: (context, opacity, child) =>
                Opacity(opacity: opacity, child: child),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: KSpace.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wordmark(),
                    const IgnorePointer(
                      child: Text('00 / ENGINE', style: KType.label),
                    ),
                    const Spacer(),
                    IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TRIANGLES  ${engine.model.triangleCount}\n'
                            'VERTICES   ${engine.model.vertexCount}\n'
                            'POINTS     ${engine.cloud.count}',
                            style: KType.mono,
                          ),
                          const SizedBox(height: KSpace.m),
                          const Divider(),
                          const SizedBox(height: KSpace.m),
                          const Text(
                            'DRAG TO ROTATE  ·  DOUBLE-TAP TO EXPLODE',
                            style: KType.label,
                          ),
                          const SizedBox(height: KSpace.l),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
