// Pose and pinhole projection for the software 3D pipeline.
//
// The model is rotated by yaw (about Y) then pitch (about X) and viewed by a
// fixed eye on the +Z axis. A point is projected by scaling X/Y with
// distance / (distance - z), so nearer geometry gets bigger. Everything is
// plain doubles held in fields: nothing is allocated when the pose changes.

import 'dart:math' as math;
import 'dart:typed_data';

/// Rotation (row-major 3x3) plus the perspective mapping to screen pixels.
class Projector {
  double m00 = 1, m01 = 0, m02 = 0;
  double m10 = 0, m11 = 1, m12 = 0;
  double m20 = 0, m21 = 0, m22 = 1;

  /// Eye distance from the model origin, in model units (millimetres).
  double distance = 460;

  /// Screen position of the model origin and pixels per model unit at z = 0.
  double cx = 0, cy = 0, scale = 1;

  /// Sets the model rotation. Positive [pitch] tips the top toward the eye;
  /// [roll] then turns the picture anticlockwise about the line of sight.
  void setPose(double yaw, double pitch, [double roll = 0]) {
    final c = math.cos(yaw), s = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    // Rows before roll: yaw about Y, then pitch about X.
    final x0 = c, x1 = 0.0, x2 = s;
    final y0 = s * sp, y1 = cp, y2 = -c * sp;
    if (roll == 0) {
      m00 = x0;
      m01 = x1;
      m02 = x2;
      m10 = y0;
      m11 = y1;
      m12 = y2;
    } else {
      final cr = math.cos(roll), sr = math.sin(roll);
      m00 = x0 * cr - y0 * sr;
      m01 = x1 * cr - y1 * sr;
      m02 = x2 * cr - y2 * sr;
      m10 = x0 * sr + y0 * cr;
      m11 = x1 * sr + y1 * cr;
      m12 = x2 * sr + y2 * cr;
    }
    m20 = -s * cp;
    m21 = sp;
    m22 = c * cp;
  }

  /// Eye position expressed in model space (the inverse rotation of +Z).
  double get eyeX => m20 * distance;
  double get eyeY => m21 * distance;
  double get eyeZ => m22 * distance;

  /// Projects a model-space point. Writes screen x, screen y and view-space
  /// depth (larger = nearer the eye) to `out[o..o+2]`.
  void project(double x, double y, double z, Float32List out, int o) {
    final vx = m00 * x + m01 * y + m02 * z;
    final vy = m10 * x + m11 * y + m12 * z;
    final vz = m20 * x + m21 * y + m22 * z;
    final w = distance / (distance - vz);
    out[o] = cx + vx * w * scale;
    out[o + 1] = cy - vy * w * scale;
    out[o + 2] = vz;
  }
}

double clampDouble(double v, double lo, double hi) =>
    v < lo ? lo : (v > hi ? hi : v);

double lerpDouble(double a, double b, double t) => a + (b - a) * t;

const double degrees = math.pi / 180;
