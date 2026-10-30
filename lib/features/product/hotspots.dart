import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../engine/math3d.dart';
import '../../engine/scene_view.dart';
import '../scene_layout.dart';

/// A labelled point on the camera.
class Hotspot {
  const Hotspot({
    required this.name,
    required this.label,
    required this.anchor,
    required this.normal,
    this.bias = 0,
    this.onLens = false,
  });

  final String name, label;

  /// On the lens: it moves along the axis with the lens's length.
  final bool onLens;

  /// Position on the model, in millimetres.
  final List<double> anchor;

  /// Which way the surface there faces; the dot fades as it turns away.
  final List<double> normal;

  /// Added to the facing value, for points that stay visible edge-on.
  final double bias;
}

const List<Hotspot> hotspots = [
  Hotspot(
    name: 'Shutter',
    label: 'TWO-STAGE SHUTTER · 1/4000 S',
    anchor: Kamra01.shutterAnchor,
    normal: [0, 1, 0],
    bias: 0.3,
  ),
  Hotspot(
    name: 'Aperture ring',
    label: 'APERTURE RING · NINE BLADES',
    anchor: Kamra01.apertureAnchor,
    normal: [0, 0.6, 0.8],
    bias: 0.1,
    onLens: true,
  ),
  Hotspot(
    name: 'Viewfinder',
    label: 'OPTICAL FINDER · 0.72X',
    anchor: Kamra01.viewfinderAnchor,
    normal: [0, 0, 1],
  ),
];

/// Keeps each hotspot glued to its point on the model.
///
/// It projects the anchors with the same pose and placement the scene
/// painter uses, and Flow repaints it whenever the pose changes. Children
/// come in pairs: the dot, then its label.
class HotspotFlowDelegate extends FlowDelegate {
  HotspotFlowDelegate({
    required this.pose,
    required this.open,
    required this.reveal,
    required this.visibility,
    required this.lens,
  }) : _transforms = [
         for (var i = 0; i < hotspots.length * 2; i++) Matrix4.identity(),
       ],
       super(repaint: Listenable.merge([pose, open, reveal, visibility, lens]));

  final ScenePose pose;

  /// The lens on the camera (an index into kLenses).
  final ValueListenable<int> lens;

  /// Index of the hotspot whose label is showing, or -1.
  final ValueListenable<int> open;

  /// 0..1 as the open label appears.
  final ValueListenable<double> reveal;

  /// 0..1 for the whole layer (it hides in X-ray mode).
  final ValueListenable<double> visibility;

  /// Size of a dot's tap target.
  static const double dotSize = 48;

  final List<Matrix4> _transforms;
  final Projector _projector = Projector();
  final Placement _at = Placement();
  final Float32List _point = Float32List(3);

  /// Screen position of hotspot [i] in a hero of this [size], and how much
  /// it faces the eye (above 0 = visible). Writes x, y into [out].
  double locate(int i, Size size, Size screen, Float32List out) {
    SceneLayout.productHero(screen, 0, _at);
    final pr = _projector
      ..cx = _at.cx
      ..cy = _at.cy
      ..scale = _at.scale
      ..setPose(pose.yaw, pose.pitch);
    final h = hotspots[i];
    final z = h.onLens ? kLenses[lens.value].z(h.anchor[2]) : h.anchor[2];
    pr.project(h.anchor[0], h.anchor[1], z - Kamra01.pivotRest, out, 0);
    return pr.m20 * h.normal[0] +
        pr.m21 * h.normal[1] +
        pr.m22 * h.normal[2] +
        h.bias;
  }

  /// The screen the hero belongs to: the hero box is the top part of it.
  Size _screen(Size hero) =>
      Size(hero.width, hero.height / SceneLayout.productHeroFraction);

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth - 2 * KSpace.m);

  @override
  void paintChildren(FlowPaintingContext context) {
    final size = context.size;
    final layer = visibility.value;
    if (layer <= 0) return;
    final screen = _screen(size);
    for (var i = 0; i < hotspots.length; i++) {
      final facing = locate(i, size, screen, _point);
      var opacity = facing * 4;
      if (opacity <= 0) continue; // turned away: not painted, not tappable
      if (opacity > 1) opacity = 1;
      opacity *= layer;
      final x = _point[0], y = _point[1];
      context.paintChild(
        i * 2,
        transform: _transforms[i * 2]
          ..setTranslationRaw(x - dotSize / 2, y - dotSize / 2, 0),
        opacity: opacity,
      );
      if (open.value != i) continue;
      // The label sits under the dot, kept inside the screen edges.
      final label = context.getChildSize(i * 2 + 1)!;
      var lx = x - label.width / 2;
      if (lx < KSpace.m) lx = KSpace.m;
      if (lx > size.width - label.width - KSpace.m) {
        lx = size.width - label.width - KSpace.m;
      }
      final r = reveal.value;
      context.paintChild(
        i * 2 + 1,
        transform: _transforms[i * 2 + 1]
          ..setTranslationRaw(lx, y + dotSize / 2 - 6 + (1 - r) * 6, 0),
        opacity: opacity * r,
      );
    }
  }

  @override
  bool shouldRepaint(HotspotFlowDelegate oldDelegate) =>
      oldDelegate.pose != pose ||
      oldDelegate.open != open ||
      oldDelegate.reveal != reveal ||
      oldDelegate.visibility != visibility;
}

/// The dot: a ring with an amber centre, in a 48 px tap target. Every few
/// seconds a faint ring spreads out from it, like a ping, to say it can be
/// tapped; the dots take turns. Only the dot repaints for it.
class HotspotDot extends StatefulWidget {
  const HotspotDot({
    super.key,
    required this.hotspot,
    required this.onTap,
    this.index = 0,
  });

  final Hotspot hotspot;
  final VoidCallback onTap;

  /// Its place in [hotspots], which sets its turn to ping.
  final int index;

  @override
  State<HotspotDot> createState() => _HotspotDotState();
}

class _HotspotDotState extends State<HotspotDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ping = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ping
        ..stop()
        ..value = 0;
    } else if (!_ping.isAnimating) {
      _ping
        ..value = (widget.index * 0.29) % 1
        ..repeat();
    }
  }

  @override
  void dispose() {
    _ping.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.hotspot.name}. ${widget.hotspot.label}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: HotspotFlowDelegate.dotSize,
          height: HotspotFlowDelegate.dotSize,
          child: RepaintBoundary(
            child: CustomPaint(painter: _DotPainter(_ping)),
          ),
        ),
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.ping) : super(repaint: ping);

  final Animation<double> ping;

  static final Paint _fill = Paint()
    ..color = KColors.ink.withValues(alpha: 0.55);
  static final Paint _ring = Paint()
    ..color = KColors.paper
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  static final Paint _centre = Paint()..color = KColors.amber;
  final Paint _wave = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // The ping spreads over the first part of each turn, then rests.
    final t = ping.value / 0.5;
    if (t > 0 && t < 1) {
      final spread = 1 - (1 - t) * (1 - t);
      _wave.color = KColors.amber.withValues(alpha: 0.6 * (1 - t));
      canvas.drawCircle(c, 9 + 13 * spread, _wave);
    }
    canvas
      ..drawCircle(c, 9, _fill)
      ..drawCircle(c, 9, _ring)
      ..drawCircle(c, 3, _centre);
  }

  @override
  bool shouldRepaint(_DotPainter oldDelegate) => oldDelegate.ping != ping;
}

/// The one-line label that appears under a tapped dot.
class HotspotLabel extends StatelessWidget {
  const HotspotLabel({super.key, required this.hotspot});

  final Hotspot hotspot;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KSpace.m,
          vertical: KSpace.s,
        ),
        decoration: ShapeDecoration(
          color: KColors.ink.withValues(alpha: 0.9),
          shape: const StadiumBorder(side: BorderSide(color: KColors.hairline)),
        ),
        child: Text(
          hotspot.label,
          maxLines: 1,
          softWrap: false,
          style: KType.label.copyWith(color: KColors.paper, fontSize: 10),
        ),
      ),
    );
  }
}
