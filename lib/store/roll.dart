// The roll of film in the camera: up to 36 frames, each one a set of
// settings rather than a picture.

import 'package:flutter/foundation.dart';

import 'shot.dart';

class Shot {
  Shot({required this.settings, required this.frame, required this.takenAt});

  final ShotSettings settings;

  /// 1 to 36.
  final int frame;
  final DateTime takenAt;

  /// Whether it has been looked at once (the first look develops it).
  bool developed = false;
}

class Roll extends ChangeNotifier {
  /// Frames on a roll.
  static const int length = 36;

  final List<Shot> _shots = [];

  List<Shot> get shots => List.unmodifiable(_shots);
  int get count => _shots.length;
  bool get full => _shots.length >= length;

  /// Takes a frame. Returns null when the roll is full.
  Shot? take(ShotSettings settings, {DateTime? at}) {
    if (full) return null;
    final shot = Shot(
      settings: settings,
      frame: _shots.length + 1,
      takenAt: at ?? DateTime.now(),
    );
    _shots.add(shot);
    notifyListeners();
    return shot;
  }

  /// A fresh roll: the old frames are gone.
  void reload() {
    if (_shots.isEmpty) return;
    _shots.clear();
    notifyListeners();
  }
}
