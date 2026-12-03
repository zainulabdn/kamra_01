import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/scene_view.dart';
import 'package:kamra_01/features/scene_layout.dart';

void main() {
  const size = Size(400, 800);

  test('the Home product sits between the top bar and the card text', () {
    final p = Placement();
    // 62 px of notch at the top; 400 px at the bottom for text and the rest.
    SceneLayout.home(const Size(402, 874), 62, 400, 0, 0, p);
    expect(p.cx, 201);
    const top = 62 + SceneLayout.homeTopReserve;
    const bottom = 874 - 400;
    expect(p.cy, (top + bottom) / 2);
    // Wide enough screen: limited by width.
    expect(p.scale, 402 * heroFill / Kamra01.width);
    // The camera (about 90 mm tall with its dials) fits in the gap.
    expect(p.cy - 49 * p.scale, greaterThanOrEqualTo(top));
    expect(p.cy + 44 * p.scale, lessThanOrEqualTo(bottom));
  });

  test('with less room the Home product shrinks instead of overlapping', () {
    for (final (size, reserve) in const [
      (Size(320, 568), 330.0),
      (Size(360, 640), 340.0),
      (Size(375, 667), 340.0),
      (Size(393, 852), 380.0),
      (Size(430, 932), 600.0),
    ]) {
      final p = Placement();
      SceneLayout.home(size, 20, reserve, 0, 0, p);
      const top = 20 + SceneLayout.homeTopReserve;
      final bottom = size.height - reserve;
      expect(p.scale, lessThanOrEqualTo(size.width * heroFill / Kamra01.width));
      if (bottom - top >= 110) {
        expect(p.cy - 49 * p.scale, greaterThanOrEqualTo(top), reason: '$size');
        expect(p.cy + 49 * p.scale, lessThanOrEqualTo(bottom), reason: '$size');
      }
      expect(p.scale, greaterThan(1.0), reason: 'still a usable size on $size');
    }
  });

  test('Home products travel with the pager and leave the screen', () {
    final a = Placement(), b = Placement();
    SceneLayout.home(size, 0, 0, 0, 0, a);
    SceneLayout.home(size, 0, 0, 0, 1, b);
    expect(a.cx - b.cx, 400 * SceneLayout.homeParallax);
    // A card one page away is fully off screen: the camera (134 mm wide)...
    expect(b.cx + Kamra01.width * b.scale / 2, lessThan(0));
    // The lens card is zoomed in.
    SceneLayout.home(size, 0, 0, 1, 0, b);
    expect(b.scale / a.scale, SceneLayout.lensZoom);
  });

  test('the product hero is larger, higher, and scrolls with the page', () {
    final home = Placement(), hero = Placement(), scrolled = Placement();
    SceneLayout.home(size, 0, 0, 0, 0, home);
    SceneLayout.productHero(size, 0, hero);
    SceneLayout.productHero(size, 120, scrolled);
    expect(hero.scale, greaterThan(home.scale));
    expect(hero.cy - scrolled.cy, 120);
    expect(hero.cy, lessThan(SceneLayout.productHeroHeight(size)));
    // The whole camera fits inside the hero section.
    final halfHeight = 40 * hero.scale * 1.15;
    expect(hero.cy + halfHeight, lessThan(SceneLayout.productHeroHeight(size)));
  });

  test('Placement.lerp moves between two placements', () {
    final a = Placement()
      ..cx = 0
      ..cy = 10
      ..scale = 1;
    final b = Placement()
      ..cx = 100
      ..cy = 30
      ..scale = 3;
    final m = Placement()..lerp(a, b, 0.25);
    expect([m.cx, m.cy, m.scale], [25, 15, 1.5]);
    m.set(b);
    expect([m.cx, m.cy, m.scale], [100, 30, 3]);
  });
}
