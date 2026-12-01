// Glue between the renderer and the widget tree.
//
// ScenePose is a Listenable holding the camera pose. A Ticker changes it and
// calls markChanged(); the painter is subscribed through `repaint:`, so a new
// frame is painted without rebuilding or laying out a single widget.

import 'package:flutter/widgets.dart';

import 'camera_model.dart';
import 'math3d.dart';
import 'renderer.dart';

/// The assembled camera body spans this much of the view's width (less on
/// short screens, see SceneLayout.home).
const double heroFill = 0.74;

class ScenePose extends ChangeNotifier {
  double yaw = 0;
  double pitch = 0;

  /// 0 = assembled, 1 = fully exploded along the lens axis.
  double explode = 0;

  /// Call once after changing any of the fields to schedule a repaint.
  void markChanged() => notifyListeners();
}

class ScenePainter extends CustomPainter {
  ScenePainter({
    required this.renderer,
    required this.pose,
    this.fill = heroFill,
    this.centerY = 0.46,
  }) : super(repaint: pose);

  final SceneRenderer renderer;
  final ScenePose pose;

  /// Fraction of the canvas width the assembled camera body takes up.
  final double fill;

  /// Vertical position of the model centre, as a fraction of the height.
  final double centerY;

  @override
  void paint(Canvas canvas, Size size) {
    final e = pose.explode;
    renderer
      ..update(
        yaw: pose.yaw,
        pitch: pose.pitch,
        explode: e,
        cx: size.width / 2,
        cy: size.height * centerY,
        // Exploded, the lens is about three times as long: pull back.
        scale: size.width * fill / Kamra01.width * lerpDouble(1, 0.52, e),
        pivotZ: lerpDouble(Kamra01.pivotRest, Kamra01.pivotExploded, e),
        distance: lerpDouble(460, 760, e),
      )
      ..draw(canvas);
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) =>
      oldDelegate.renderer != renderer ||
      oldDelegate.pose != pose ||
      oldDelegate.fill != fill ||
      oldDelegate.centerY != centerY;
}
