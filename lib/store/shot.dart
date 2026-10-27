// What a photo is: the settings it was taken with. The street is
// generated and the optics are arithmetic, so these numbers are enough to
// draw the photo again, at any size, whenever it is looked at.

import 'dart:math' as math;

import '../engine/camera_model.dart';
import '../engine/lcd.dart';

/// The settings a frame is drawn with. [ShotSettings] is a photo (fixed);
/// [LiveFrame] is the viewfinder (changing every frame, never reallocated).
abstract interface class Frame {
  /// Index into kLenses.
  int get lens;
  double get fNumber;

  /// Exposure time in seconds.
  double get shutter;
  int get iso;

  /// Focus distance in metres.
  double get focus;

  /// Where the camera points, in radians, right and up.
  double get panX;
  double get panY;

  /// Film look: 0 standard, 1 monochrome, 2 warm.
  int get look;

  /// Seconds into the street's clock (where the traffic is).
  double get time;

  /// Seed for the grain.
  int get seed;
}

class ShotSettings implements Frame {
  const ShotSettings({
    required this.lens,
    required this.fNumber,
    required this.shutter,
    required this.iso,
    required this.focus,
    this.panX = 0,
    this.panY = 0,
    this.look = 0,
    this.time = 0,
    this.seed = 0,
  });

  /// A copy of whatever [frame] is showing right now.
  ShotSettings.of(Frame frame)
    : lens = frame.lens,
      fNumber = frame.fNumber,
      shutter = frame.shutter,
      iso = frame.iso,
      focus = frame.focus,
      panX = frame.panX,
      panY = frame.panY,
      look = frame.look,
      time = frame.time,
      seed = frame.seed;

  @override
  final int lens;
  @override
  final double fNumber;
  @override
  final double shutter;
  @override
  final int iso;
  @override
  final double focus;
  @override
  final double panX, panY;
  @override
  final int look;
  @override
  final double time;
  @override
  final int seed;

  /// How many stops brighter than a correct exposure the frame comes out
  /// (negative = darker).
  double get exposureError => Exposure.error(fNumber, shutter, iso);
}

/// The viewfinder's settings: mutable, so a running view allocates nothing.
class LiveFrame implements Frame {
  @override
  int lens = kKitLens;
  @override
  double fNumber = 2.8;
  @override
  double shutter = 1 / 30;
  @override
  int iso = 3200;
  @override
  double focus = 4;
  @override
  double panX = 0, panY = 0;
  @override
  int look = 0;
  @override
  double time = 0;
  @override
  int seed = 0;
}

/// Exposure arithmetic and the stops each dial clicks through.
abstract final class Exposure {
  /// Brightness of the street at night, as an exposure value at ISO 100.
  static const double sceneEv = 3;

  static const List<double> apertures = [1.4, 2, 2.4, 2.8, 4, 5.6, 8, 11, 16];
  static const List<double> shutters = [
    1 / 2000,
    1 / 1000,
    1 / 500,
    1 / 250,
    1 / 125,
    1 / 60,
    1 / 30,
    1 / 15,
    1 / 8,
    1 / 4,
    1 / 2,
    1,
  ];
  static const List<int> isos = [100, 200, 400, 800, 1600, 3200, 6400];

  /// The apertures lens [lens] can use: from its widest to f/16.
  static List<double> aperturesFor(int lens) => [
    for (final f in apertures)
      if (f >= kLenses[lens].fNumber - 1e-9) f,
  ];

  static double log2(double x) => math.log(x) / math.ln2;

  /// Stops over (positive) or under (negative) a correct exposure.
  static double error(double fNumber, double shutter, int iso) {
    final settings = log2(fNumber * fNumber / shutter) - log2(iso / 100);
    return sceneEv - settings;
  }

  /// "1/125" or "1S".
  static void writeShutter(LcdBuffer b, double t) {
    if (t >= 1) {
      b
        ..addInt(t.round())
        ..addText('S');
    } else {
      b
        ..addText('1/')
        ..addInt((1 / t).round());
    }
  }

  /// "F2.8".
  static void writeAperture(LcdBuffer b, double f) {
    b.addText('F');
    final whole = f.floor();
    b.addInt(whole);
    final tenth = ((f - whole) * 10).round();
    if (f < 10 && tenth != 0) {
      b
        ..addText('.')
        ..addInt(tenth);
    }
  }
}
