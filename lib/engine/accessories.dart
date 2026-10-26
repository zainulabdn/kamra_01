// The accessories, generated like the camera: no model files.
//
// Each one is a few convex parts stacked along Y (separated by horizontal
// planes), sometimes with a thin plate stuck to one face, or a single ring.
// Both have an exact draw order without a depth buffer: of two parts
// separated by a plane, the one on the eye's side of it is drawn later.

import 'dart:typed_data';

import 'generators.dart';
import 'mesh.dart';

/// Where a part sits in a stack: the Y extent of its group, and for a plate
/// stuck to a face of its group's main part, which face (+1 = the +Z face,
/// -1 = the -Z face) and that face's Z.
class _Slot {
  const _Slot(
    this.lo,
    this.hi, {
    this.plate = 0,
    this.plane = 0,
    this.rank = 0,
  });
  final double lo, hi;
  final int plate;
  final double plane;

  /// Fixed order inside a group for parts that are not plates.
  final int rank;
}

PartKeyer _stackKeyer(List<_Slot> slots) =>
    (model, ex, ey, ez, explode, shift, Float64List k1, Float64List k2) {
      for (var i = 0; i < slots.length; i++) {
        final s = slots[i];
        // Groups further from the eye along Y are drawn first.
        k1[i] = -(ey < s.lo ? s.lo - ey : (ey > s.hi ? ey - s.hi : 0.0));
        k2[i] = s.plate == 0
            ? s.rank.toDouble()
            : ((s.plate > 0) == (ez > s.plane) ? 100.0 : -100.0);
      }
    };

const int _amber = 0xFFFFB000;

/// A round lens hood: a flared tube with an amber alignment mark.
Model buildHood() {
  final r = ring(
    rIn: 23.2,
    rOut: 24.6,
    rOutFront: 27,
    z0: 0,
    z1: 18,
    chamfer: 0.5,
    segments: 64,
  );
  // A flat dot just proud of the outside: facing away it is culled, facing
  // the eye it is on top, so drawing it last is always right.
  // The outside flares from 24.6 to 27 mm over 18 mm; the dot sits 4 mm
  // from the back, a hair above the surface.
  final mark = disc(
    1.1,
    0,
    rings: 1,
    segments: 16,
  ).zToY().translated(0, 24.6 + 2.4 * 4 / 18 + 0.08, 4);
  return Model(
    [
      Part('hood inner', r.inner, color: 0xFF0B0B0C, role: Role.inner),
      Part(
        'hood',
        r.hull,
        color: 0xFF1B1B1E,
        surface: Surface.satin,
        role: Role.hull,
      ),
      Part('mark', mark, color: _amber, surface: Surface.satin),
    ],
    keyer: _stackKeyer(const [
      _Slot(-1, 30, rank: 0),
      _Slot(-1, 30, rank: 1),
      _Slot(-1, 30, rank: 2),
    ]),
  );
}

/// A small hot-shoe flash: foot, body, head, a window on the front of the
/// head and an amber ready light on the back of the body.
Model buildFlash() {
  return Model(
    [
      Part(
        'foot',
        roundedBox(18, 3, 16, 0.6, k: 1).translated(0, 1.5, 0),
        color: 0xFF5A5A60,
        surface: Surface.satin,
      ),
      Part(
        'body',
        roundedBox(26, 28, 20, 2.5).translated(0, 17, 0),
        color: 0xFF1E1E21,
      ),
      Part(
        'head',
        roundedBox(30, 15, 24, 3).translated(0, 38.5, 1),
        color: 0xFF26262A,
      ),
      Part(
        'window',
        roundedBox(24, 9.6, 1, 0.4, k: 1).translated(0, 38.5, 13.5),
        color: 0xFFE9E4D6,
        surface: Surface.satin,
      ),
      Part(
        'ready light',
        disc(
          2.2,
          0,
          rings: 1,
          segments: 20,
        ).facingBack().translated(7, 25, -10.02),
        color: _amber,
        surface: Surface.satin,
      ),
    ],
    keyer: _stackKeyer(const [
      _Slot(0, 3),
      _Slot(3, 31),
      _Slot(31, 46),
      _Slot(31, 46, plate: 1, plane: 13),
      _Slot(3, 31, plate: -1, plane: -10),
    ]),
  );
}

/// A thumb grip for the hot shoe: a foot, a short riser and the rest.
Model buildThumbGrip() {
  return Model(
    [
      Part(
        'foot',
        roundedBox(18, 2.4, 16, 0.6, k: 1).translated(0, 1.2, 0),
        color: 0xFF5A5A60,
        surface: Surface.satin,
      ),
      Part(
        'riser',
        roundedBox(9, 9, 7, 1.2, k: 2).translated(0, 6.9, -3),
        color: 0xFF1B1B1E,
      ),
      Part(
        'rest',
        roundedBox(26, 14, 7, 3).translated(-2, 18.4, -5),
        color: 0xFF202024,
      ),
      Part(
        'pad',
        roundedBox(20, 8, 0.8, 0.3, k: 1).translated(-2, 18.4, -8.9),
        color: 0xFF34343A,
        surface: Surface.satin,
      ),
    ],
    keyer: _stackKeyer(const [
      _Slot(0, 2.4),
      _Slot(2.4, 11.4),
      _Slot(11.4, 25.4),
      _Slot(11.4, 25.4, plate: -1, plane: -8.5),
    ]),
  );
}

/// An amber soft release on a short silver stem.
Model buildSoftRelease() {
  return Model([
    Part(
      'stem',
      lathe([0, 0, 1.6, 0, 1.6, 4], segments: 24).zToY(),
      color: 0xFFA6A6AB,
      surface: Surface.satin,
    ),
    Part(
      'button',
      lathe([0, 4, 6, 4, 6, 5.6, 5.2, 6.6, 0, 7.2], segments: 48).zToY(),
      color: _amber,
      surface: Surface.satin,
    ),
  ], keyer: _stackKeyer(const [_Slot(0, 4), _Slot(4, 7.2)]));
}

/// Accessory models by catalogue id.
final Map<String, Model Function()> kAccessoryModels = {
  'hood': buildHood,
  'flash': buildFlash,
  'grip': buildThumbGrip,
  'release': buildSoftRelease,
};
