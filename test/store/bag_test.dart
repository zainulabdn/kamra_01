import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/store/bag.dart';
import 'package:kamra_01/store/catalog.dart';

void main() {
  test('the camera costs the body plus the lens on it', () {
    expect(cameraPrice(kKitLens), 1890, reason: 'the price on every card');
    for (var i = 0; i < kLenses.length; i++) {
      expect(cameraPrice(i), kBodyPrice + kLensPrices[i]);
    }
    expect(kLensItems.map((i) => i.price), kLensPrices);
  });

  test('the same thing merges; a different finish or lens does not', () {
    final bag = Bag();
    var notified = 0;
    bag.addListener(() => notified++);
    bag
      ..add(kCamera, finish: 0, lens: 1)
      ..add(kCamera, finish: 0, lens: 1)
      ..add(kCamera, finish: 1, lens: 1)
      ..add(kCamera, finish: 0, lens: 2);
    expect(bag.lines.length, 3);
    expect(bag.count, 4);
    expect(bag.total, 3 * cameraPrice(1) + cameraPrice(2));
    expect(notified, 4);
  });

  test('a line at zero leaves the bag, and lines stop at 99', () {
    final bag = Bag()..add(itemById('flash'));
    final line = bag.lines.single;
    expect(bag.change(line, -1), isTrue);
    expect(bag.lines, isEmpty);
    expect(bag.change(line, 1), isFalse, reason: 'a removed line is gone');

    bag.add(itemById('grip'));
    final grip = bag.lines.single;
    bag.change(grip, 500);
    expect(grip.quantity, Bag.maxQuantity);
    bag.add(itemById('grip'));
    expect(grip.quantity, Bag.maxQuantity);
    expect(bag.total, Bag.maxQuantity * itemById('grip').price);
  });

  test('every shop item has a price, specs or copy, and a unique id', () {
    final ids = kShopItems.map((i) => i.id).toSet();
    expect(ids.length, kShopItems.length);
    for (final item in kShopItems) {
      expect(item.price, greaterThan(0), reason: item.id);
      expect(item.copy, isNotEmpty, reason: item.id);
    }
  });
}
