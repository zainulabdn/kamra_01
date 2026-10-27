// A thin wrapper over HapticFeedback with a rate limit, so that a fast spin
// across many detents gives a few crisp ticks instead of one long buzz.

import 'package:flutter/services.dart';

abstract final class Haptics {
  static int _lastTick = 0;

  /// Shortest gap between two ticks, in milliseconds.
  static const int minGapMs = 80;

  /// Test hook: replaces the clock and records what would have been played.
  static int Function() now = _wallClock;
  static void Function(String kind)? onPlay;

  static int _wallClock() => DateTime.now().millisecondsSinceEpoch;

  static void _play(String kind, Future<void> Function() feedback) {
    onPlay?.call(kind);
    feedback();
  }

  /// A detent or an aperture stop. Dropped if another tick was just played.
  static void tick() {
    final t = now();
    // (A clock that jumps backwards must not silence the ticks.)
    if (t >= _lastTick && t - _lastTick < minGapMs) return;
    _lastTick = t;
    _play('tick', HapticFeedback.selectionClick);
  }

  /// A mode toggle.
  static void toggle() => _play('toggle', HapticFeedback.lightImpact);

  /// Something was added to the bag.
  static void confirm() => _play('confirm', HapticFeedback.mediumImpact);

  /// The shutter fired.
  static void shutter() => _play('shutter', HapticFeedback.heavyImpact);
}
