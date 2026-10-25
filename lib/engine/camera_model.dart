// The KAMRA 01 camera, assembled from generated parts.
//
// Canvas has no depth buffer, so the order parts are drawn in is the whole
// trick. Every group of parts is separated from the body by a plane (front,
// back, top), and whichever side of that plane the eye is on decides who is
// drawn first, which is exact rather than a guess. Along the lens axis each
// ring is split into an inside wall and a hull, and the glass inside it is
// drawn between the two.

import 'dart:math' as math;
import 'dart:typed_data';

import 'generators.dart';
import 'mesh.dart';

/// Layout constants, in millimetres. +X is right, +Y up, +Z out of the lens.
abstract final class Kamra01 {
  static const double width = 134;
  static const double frontZ = 15;
  static const double backZ = -15;

  /// Seam between the body and the top plate, and the top of the plate.
  static const double seamY = 22;
  static const double topY = 40;

  /// Lens axis.
  static const double lensX = 4;
  static const double lensY = -8;

  /// Z of the middle of the camera at rest and fully exploded, used as the
  /// rotation pivot so the model stays centred.
  static const double pivotRest = 8;
  static const double pivotExploded = 92;

  // Hotspot anchors for the product page (model space).
  static const List<double> shutterAnchor = [-46, 44.8, 2];
  static const List<double> apertureAnchor = [lensX, lensY + 24.5, 34];
  static const List<double> viewfinderAnchor = [45, 31, 17.5];
}

/// A lens for KAMRA 01. The three share the mount, the rings' diameters and
/// the glass; they differ in how long they are, which is what sets the
/// focal length.
class LensSpec {
  const LensSpec({
    required this.focal,
    required this.fNumber,
    required this.stretch,
  });

  /// Focal length in millimetres and the widest aperture.
  final int focal;
  final double fNumber;

  /// Length relative to the 35.
  final double stretch;

  /// "35 F/1.4".
  String get label {
    final f = fNumber == fNumber.roundToDouble()
        ? fNumber.toStringAsFixed(1)
        : '$fNumber';
    return '$focal F/$f';
  }

  /// Where a point [z35] millimetres along the 35 sits on this lens. The
  /// mount stays where it is; the rest stretches or shrinks.
  double z(double z35) => Kamra01.frontZ + (z35 - Kamra01.frontZ) * stretch;

  /// The front of the lens (the 35 ends at 48.5 mm).
  double get frontZ => z(48.5);
}

/// The lens line-up, shortest first. The 35 is the one the camera comes
/// with.
const List<LensSpec> kLenses = [
  LensSpec(focal: 28, fNumber: 2, stretch: 0.86),
  LensSpec(focal: 35, fNumber: 1.4, stretch: 1),
  LensSpec(focal: 90, fNumber: 2.4, stretch: 1.9),
];
const int kKitLens = 1;

const int _black = 0xFF19191C;
const int _silver = 0xFFA6A6AB;
const int _amber = 0xFFFFB000;

Model buildKamra01({LensSpec? lens}) {
  lens ??= kLenses[kKitLens];
  const lx = Kamra01.lensX, ly = Kamra01.lensY;
  final z = lens.z;
  // A shorter lens has flatter glass, so each piece still fits wholly inside
  // its ring.
  final sag = lens.stretch < 1 ? lens.stretch : 1.0;
  Mesh onAxis(Mesh m) => m.translated(lx, ly, 0);
  final parts = <Part>[];

  // --- Body and top plate -------------------------------------------------
  parts.add(
    Part(
      'body',
      roundedBox(
        134,
        60,
        30,
        2,
        cornerRadius: 12,
        k: 2,
        kCorner: 6,
      ).translated(0, -8, 0),
      color: 0xFF202024,
      stack: 0,
    ),
  );
  parts.add(
    Part(
      'top plate',
      roundedBox(
        134,
        18,
        30,
        2,
        cornerRadius: 12,
        k: 2,
        kCorner: 6,
      ).translated(0, 31, 0),
      color: _silver,
      surface: Surface.satin,
      stack: 1,
    ),
  );

  // --- Front of the body --------------------------------------------------
  parts.add(
    Part(
      'grip',
      roundedBox(18, 48, 8, 2.5).translated(-44, -8, 19),
      color: 0xFF141416,
      zone: Zone.front,
      slabMin: -53,
      slabMax: -35,
    ),
  );
  parts.add(
    Part(
      'viewfinder frame',
      roundedBox(
        16,
        2,
        10,
        0.6,
        cornerRadius: 2.2,
        k: 2,
        kCorner: 3,
      ).yToZ().translated(45, 31, 16),
      density: 2,
      color: 0xFF111113,
      surface: Surface.satin,
      zone: Zone.front,
      slabMin: 37,
      slabMax: 53,
      stack: 0,
      stackPlane: 17,
    ),
  );
  parts.add(
    Part(
      'viewfinder glass',
      roundedBox(
        12.4,
        0.6,
        6.4,
        0.25,
        cornerRadius: 1.2,
        k: 1,
        kCorner: 3,
      ).yToZ().translated(45, 31, 17.3),
      color: 0xFF1B2836,
      surface: Surface.satin,
      zone: Zone.front,
      slabMin: 37,
      slabMax: 53,
      stack: 1,
      stackPlane: 17,
    ),
  );

  // --- Lens: everything on the lens axis ----------------------------------
  const lensMin = lx - 27, lensMax = lx + 27;
  void lensPart(
    String name,
    Mesh mesh,
    Role role, {
    required int color,
    Surface surface = Surface.matte,
    double explode = 0,
    bool sortTriangles = false,
    double? anchorZ,
    double density = 2.2,
  }) {
    parts.add(
      Part(
        name,
        onAxis(mesh),
        anchorZ: anchorZ,
        density: density,
        color: color,
        surface: surface,
        explode: explode,
        zone: Zone.front,
        role: role,
        slabMin: lensMin,
        slabMax: lensMax,
        sortTriangles: sortTriangles,
        // The throat and the sensor belong to the body; everything else on
        // the axis comes off with the lens.
        detachable: name != 'throat' && name != 'sensor',
      ),
    );
  }

  void lensRing(
    String name, {
    required double rIn,
    required double rOut,
    double? rOutFront,
    required double z0,
    required double z1,
    required double explode,
    required int color,
    Surface surface = Surface.satin,
    double chamfer = 0.4,
    ({double from, double to, int teeth})? knurl,
  }) {
    final r = ring(
      rIn: rIn,
      rOut: rOut,
      rOutFront: rOutFront,
      z0: z(z0),
      z1: z(z1),
      chamfer: chamfer,
      knurl: knurl == null
          ? null
          : (from: z(knurl.from), to: z(knurl.to), teeth: knurl.teeth),
    );
    lensPart(
      '$name inner',
      r.inner,
      Role.inner,
      color: 0xFF0B0B0C,
      explode: explode,
      density: 0.5,
    );
    lensPart(
      name,
      r.hull,
      Role.hull,
      color: color,
      surface: surface,
      explode: explode,
    );
  }

  void glass(
    String name, {
    required double radius,
    required double zBack,
    required double zFront,
    required double sagFront,
    required double sagBack,
    required double explode,
  }) {
    // Glass keeps its thickness (thin rims keep the draw order exact);
    // only its place along the axis follows the lens's length.
    final centre = z((zBack + zFront) / 2), half = (zFront - zBack) / 2;
    lensPart(
      name,
      lensElement(
        radius: radius,
        zFront: centre + half,
        zBack: centre - half,
        sagFront: sagFront * sag,
        sagBack: sagBack * sag,
      ),
      Role.content,
      color: _amber,
      surface: Surface.glass,
      explode: explode,
      anchorZ: centre,
    );
  }

  // Back to front. Explode distances grow toward the front so the parts
  // never swap places; rings and the glass inside them travel different
  // distances, which is what pulls the glass out into view.
  lensPart(
    'throat',
    disc(19, 15.15),
    Role.content,
    color: 0xFF050506,
    density: 0.3,
  );
  lensPart(
    'sensor',
    roundedBox(23.5, 0.8, 15.6, 0.3, k: 1).yToZ().translated(0, 0, 15.7),
    Role.content,
    color: 0xFF1F5566,
    surface: Surface.satin,
    explode: 14,
  );
  lensRing(
    'mount',
    rIn: 19,
    rOut: 27,
    z0: 15,
    z1: 19,
    explode: 30,
    color: 0xFFB9B9BE,
    chamfer: 0.6,
  );
  glass(
    'element 5',
    radius: 12.5,
    zBack: 20.9,
    zFront: 21.9,
    sagFront: 0.5,
    sagBack: 1.6,
    explode: 42,
  );
  glass(
    'element 4',
    radius: 14,
    zBack: 24.6,
    zFront: 25.6,
    sagFront: 1.4,
    sagBack: 1.4,
    explode: 50,
  );
  glass(
    'element 3',
    radius: 15.5,
    zBack: 28.6,
    zFront: 29.6,
    sagFront: 1,
    sagBack: -0.5,
    explode: 58,
  );
  lensRing(
    'focus ring',
    rIn: 21.5,
    rOut: 25.5,
    z0: 19,
    z1: 31,
    explode: 80,
    color: _black,
    knurl: (from: 21, to: 29, teeth: 44),
  );
  lensPart(
    'iris',
    iris(outer: 18, aperture: 6.5, z: z(33.5)),
    Role.content,
    color: 0xFF4A4A52,
    surface: Surface.satin,
    explode: 90,
  );
  lensRing(
    'aperture ring',
    rIn: 20.5,
    rOut: 24.5,
    z0: 31,
    z1: 37,
    explode: 104,
    color: 0xFF98989D,
    knurl: (from: 32.2, to: 35.8, teeth: 24),
  );
  glass(
    'element 2',
    radius: 17.5,
    zBack: 37.8,
    zFront: 38.8,
    sagFront: 1.6,
    sagBack: -0.6,
    explode: 116,
  );
  lensRing(
    'front barrel',
    rIn: 20.5,
    rOut: 24,
    rOutFront: 23.8,
    z0: 37,
    z1: 43.4,
    explode: 132,
    color: _black,
  );
  // The one amber line on the lens: a thin band, like a maker's ring.
  lensRing(
    'accent ring',
    rIn: 20.5,
    rOut: 24.1,
    z0: 43.4,
    z1: 44.2,
    explode: 132,
    color: _amber,
    chamfer: 0.15,
  );
  // The front element sits wholly inside this ring: glass that straddled
  // two rings could not be drawn in a correct order from the side. Glass
  // also keeps a thin rim (1 mm) and stays 2 mm clear of every bore it
  // slides through, which is what makes the hand-over from "inside the
  // ring" to "outside it" exact up to about 75 degrees off the lens axis.
  lensRing(
    'filter ring',
    rIn: 20.5,
    rOut: 23.5,
    rOutFront: 23,
    z0: 44.2,
    z1: 48.5,
    explode: 132,
    color: _black,
  );
  glass(
    'element 1',
    radius: 18.4,
    zBack: 45.2,
    zFront: 46.2,
    sagFront: 1.9,
    sagBack: 0.6,
    explode: 152,
  );

  // --- Back of the body ---------------------------------------------------
  parts.add(
    Part(
      'rear screen bezel',
      roundedBox(
        62,
        1.2,
        40,
        0.5,
        cornerRadius: 3,
        k: 1,
        kCorner: 3,
      ).yToZ().translated(-10, -8, -15.6),
      color: 0xFF0D0D0F,
      zone: Zone.back,
      slabMin: -41,
      slabMax: 21,
      stack: 0,
      stackPlane: -16.2,
    ),
  );
  parts.add(
    Part(
      'rear screen',
      roundedBox(
        57,
        0.4,
        35,
        0.15,
        cornerRadius: 1.5,
        k: 1,
        kCorner: 2,
      ).yToZ().translated(-10, -8, -16.4),
      color: 0xFF151B22,
      surface: Surface.satin,
      zone: Zone.back,
      slabMin: -41,
      slabMax: 21,
      stack: 1,
      stackPlane: -16.2,
    ),
  );
  parts.add(
    Part(
      'eyepiece',
      roundedBox(
        14,
        3,
        10,
        1,
        cornerRadius: 3,
        k: 2,
        kCorner: 3,
      ).yToZ().translated(45, 31, -16.5),
      density: 2,
      color: 0xFF121214,
      zone: Zone.back,
      slabMin: 34,
      slabMax: 56,
      stack: 0,
      stackPlane: -18,
    ),
  );
  parts.add(
    Part(
      'eyepiece glass',
      roundedBox(
        9,
        0.5,
        5.6,
        0.2,
        cornerRadius: 1.5,
        k: 1,
        kCorner: 2,
      ).yToZ().translated(45, 31, -18.25),
      color: 0xFF1B2836,
      surface: Surface.satin,
      zone: Zone.back,
      slabMin: 34,
      slabMax: 56,
      stack: 1,
      stackPlane: -18,
    ),
  );
  parts.add(
    Part(
      'rear dial',
      Mesh.merge([
        lathe([9, 0, 9, 0.3], segments: 32),
        knurledBand(radius: 9, z0: 0.3, z1: 1.6, teeth: 26),
        lathe([9, 1.6, 9, 1.7, 8.3, 2.4, 0, 2.4], segments: 32),
      ]).facingBack().translated(45, -6, -15),
      density: 2,
      color: _silver,
      surface: Surface.satin,
      zone: Zone.back,
      slabMin: 34,
      slabMax: 56,
      stack: 0,
    ),
  );

  // --- Top plate ----------------------------------------------------------
  parts.add(
    Part(
      'shutter collar',
      lathe([
        7,
        0,
        7,
        2,
        6.2,
        2.6,
        0,
        2.6,
      ], segments: 32).zToY().translated(-46, 40, 2),
      density: 2,
      color: _silver,
      surface: Surface.satin,
      zone: Zone.top,
      slabMin: -53,
      slabMax: -39,
      stack: 0,
      stackPlane: 42.6,
    ),
  );
  parts.add(
    Part(
      'shutter button',
      lathe([
        4.6,
        0,
        4.6,
        1.4,
        3.8,
        2,
        0,
        2.2,
      ], segments: 32).zToY().translated(-46, 42.6, 2),
      density: 2,
      color: _amber,
      surface: Surface.satin,
      zone: Zone.top,
      slabMin: -53,
      slabMax: -39,
      stack: 1,
      stackPlane: 42.6,
    ),
  );
  parts.add(
    Part(
      'hot shoe',
      roundedBox(20, 2.4, 18, 0.8).translated(2, 41.2, 0),
      density: 2,
      color: 0xFF5A5A60,
      surface: Surface.satin,
      zone: Zone.top,
      slabMin: -8,
      slabMax: 12,
    ),
  );
  parts.add(
    Part(
      'mode dial',
      Mesh.merge([
        lathe([9.5, 0, 9.5, 0.8], segments: 36),
        knurledBand(radius: 9.5, z0: 0.8, z1: 5, teeth: 30),
        lathe([9.5, 5, 9.5, 5.2, 8.7, 6, 0, 6], segments: 36),
      ]).zToY().translated(42, 40, 0),
      density: 2,
      color: _silver,
      surface: Surface.satin,
      zone: Zone.top,
      slabMin: 31.5,
      slabMax: 52.5,
    ),
  );

  return Model(parts, keyer: _kamraKeys);
}

const double _band = 10000;
const double _slab = 5000;

/// Angles off the lens axis between which the "is this glass inside its
/// ring" test moves from the middle of the rim to the far end of the glass.
const double _sideOnFrom = 68 * math.pi / 180;
const double _sideOnTo = 84 * math.pi / 180;

/// Draw order for KAMRA 01. See the note at the top of this file.
///
/// k1 puts whole groups in order: zones by which side of their plane the eye
/// is on, then groups inside a zone by how far their X slab is from the eye.
/// k2 orders the parts of one group: along the lens axis by distance from the
/// eye (far end for an inside wall, rim for glass, near end for a hull).
void _kamraKeys(
  Model model,
  double eyeX,
  double eyeY,
  double eyeZ,
  double explode,
  double shift,
  Float64List k1,
  Float64List k2,
) {
  final frontLater = eyeZ > Kamra01.frontZ;
  final backLater = eyeZ < Kamra01.backZ;
  final topLater = eyeY > Kamra01.topY;
  final bodyFirst = eyeY > Kamra01.seamY;
  final parts = model.parts;
  for (var i = 0; i < parts.length; i++) {
    final p = parts[i];
    final int band;
    final bool beyondStackPlane;
    switch (p.zone) {
      case Zone.base:
        k1[i] = 3 * _band;
        k2[i] = (p.stack == 0) == bodyFirst ? 0 : 1;
        continue;
      case Zone.front:
        band = frontLater ? 5 : 1;
        beyondStackPlane = eyeZ > p.stackPlane;
      case Zone.back:
        band = backLater ? 4 : 2;
        beyondStackPlane = eyeZ < p.stackPlane;
      case Zone.top:
        band = topLater ? 6 : 0;
        beyondStackPlane = eyeY > p.stackPlane;
    }
    final d = eyeX < p.slabMin
        ? p.slabMin - eyeX
        : (eyeX > p.slabMax ? eyeX - p.slabMax : 0.0);
    k1[i] = band * _band + (_slab - d);

    if (p.role == Role.solid) {
      k2[i] = (beyondStackPlane ? p.stack : -p.stack).toDouble();
      continue;
    }
    final travel = p.explode * explode + (p.detachable ? shift : 0);
    final z0 = p.minZ + travel;
    final z1 = p.maxZ + travel;
    final d0 = (z0 - eyeZ).abs(), d1 = (z1 - eyeZ).abs();
    final near = eyeZ < z0 ? d0 : (eyeZ > z1 ? d1 : 0.0);
    switch (p.role) {
      case Role.inner:
        k2[i] = -(d0 > d1 ? d0 : d1);
      case Role.content:
        // Glass counts as inside a ring until the middle of its rim has
        // left it. Seen nearly side-on that is too early (the ring wall
        // still hides the part that is inside), so there the test moves to
        // the far end of the glass: inside until all of it has left.
        final a = p.anchorZ + travel;
        final axial = (a - eyeZ).abs();
        final dx = eyeX - Kamra01.lensX, dy = eyeY - Kamra01.lensY;
        final offAxis = math.atan2(math.sqrt(dx * dx + dy * dy), axial);
        var sideOn = (offAxis - _sideOnFrom) / (_sideOnTo - _sideOnFrom);
        sideOn = sideOn < 0 ? 0 : (sideOn > 1 ? 1 : sideOn);
        final farHalf = eyeZ > a ? p.anchorZ - p.minZ : p.maxZ - p.anchorZ;
        k2[i] = -(axial + farHalf * sideOn) - 0.004;
      case Role.hull:
        // Where two rings touch, the far ring's hull has the same distance
        // as the near ring's inside wall and must be drawn first, because
        // the near ring hides it. Glass inside a ring the eye is level with
        // has the same distance as the hull (zero) and must come before it.
        // Hence the small biases.
        k2[i] = -near - 0.002;
      case Role.solid:
        break;
    }
  }
}
