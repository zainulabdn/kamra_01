// The bag: lines of items with quantities. There is no checkout.

import 'package:flutter/foundation.dart';

import '../engine/camera_model.dart';
import '../engine/finishes.dart';
import 'catalog.dart';

class BagLine {
  BagLine(this.item, {this.finish, this.lens, this.quantity = 1});

  final Item item;

  /// For the camera: which finish and which lens.
  final int? finish, lens;
  int quantity;

  /// Lines with the same key are the same thing and merge.
  String get key => '${item.id}/${finish ?? '-'}/${lens ?? '-'}';

  int get unitPrice => item.kind == ItemKind.camera && lens != null
      ? cameraPrice(lens!)
      : item.price;

  /// "SILVER · 35 F/1.4" for the camera, the tagline for anything else.
  String get detail {
    if (item.kind != ItemKind.camera) return item.tagline.toUpperCase();
    return '${kFinishes[finish ?? 0].name} · ${kLenses[lens ?? kKitLens].label}';
  }
}

class Bag extends ChangeNotifier {
  final List<BagLine> _lines = [];

  /// The most a line can hold.
  static const int maxQuantity = 99;

  List<BagLine> get lines => List.unmodifiable(_lines);

  /// Items in the bag, counting quantities.
  int get count => _lines.fold(0, (sum, l) => sum + l.quantity);

  int get total => _lines.fold(0, (sum, l) => sum + l.unitPrice * l.quantity);

  /// Adds one of [item], merging with a line that is the same thing.
  void add(Item item, {int? finish, int? lens}) {
    final line = BagLine(item, finish: finish, lens: lens);
    final same = _lines.where((l) => l.key == line.key).firstOrNull;
    if (same == null) {
      _lines.add(line);
    } else if (same.quantity < maxQuantity) {
      same.quantity++;
    } else {
      return;
    }
    notifyListeners();
  }

  /// Changes [line] by [by]; a line at zero leaves the bag. Returns whether
  /// anything changed.
  bool change(BagLine line, int by) {
    final next = (line.quantity + by).clamp(0, maxQuantity);
    if (next == line.quantity || !_lines.contains(line)) return false;
    if (next == 0) {
      _lines.remove(line);
    } else {
      line.quantity = next;
    }
    notifyListeners();
    return true;
  }

  void clear() {
    if (_lines.isEmpty) return;
    _lines.clear();
    notifyListeners();
  }
}
