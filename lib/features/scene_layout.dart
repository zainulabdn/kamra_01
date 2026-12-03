import 'dart:ui';

import '../engine/camera_model.dart';
import '../engine/scene_view.dart';

/// Where a product is drawn: the screen position of its pivot and how many
/// pixels a millimetre takes. Mutable and reused, never allocated per frame.
class Placement {
  double cx = 0, cy = 0, scale = 1;

  void set(Placement other) {
    cx = other.cx;
    cy = other.cy;
    scale = other.scale;
  }

  /// Moves [t] of the way from [a] to [b].
  void lerp(Placement a, Placement b, double t) {
    cx = a.cx + (b.cx - a.cx) * t;
    cy = a.cy + (b.cy - a.cy) * t;
    scale = a.scale + (b.scale - a.scale) * t;
  }
}

/// Every place the product can sit, as a function of the screen size. Home
/// and the product page both use these, which is what lets the camera glide
/// from one to the other.
abstract final class SceneLayout {
  /// Screen widths a Home product travels per page: a little less than the
  /// page and less than any text layer, so it reads as sitting behind them.
  static const double homeParallax = 0.92;

  /// The lens-only card shows the lens larger than it is on the camera.
  static const double lensZoom = 2.05;

  /// Height kept clear at the top of Home for the bar.
  static const double homeTopReserve = 64;

  /// The tallest thing drawn on Home, in millimetres, with a little air.
  static const double _homeProductHeight = 98;

  /// Home card [card] while the pager is at [page]. The product sits in the
  /// middle of the space between the top bar and the card text, and shrinks
  /// on short screens so it never runs into either.
  ///
  /// [insetTop] is the safe area at the top; [bottomReserve] is everything
  /// at the bottom that is not for the product (the card text, measured by
  /// HomeLayout, plus the safe area).
  static void home(
    Size size,
    double insetTop,
    double bottomReserve,
    int card,
    double page,
    Placement out,
  ) {
    final top = insetTop + homeTopReserve;
    var bottom = size.height - bottomReserve;
    if (bottom < top + 110) bottom = top + 110;
    final byWidth = size.width * heroFill / Kamra01.width;
    final byHeight = (bottom - top) / _homeProductHeight;
    out
      ..cx = size.width / 2 + (card - page) * size.width * homeParallax
      ..cy = (top + bottom) / 2
      ..scale =
          (byWidth < byHeight ? byWidth : byHeight) *
          (card == 1 ? lensZoom : 1);
  }

  /// Height of the product page's 360 section, as a part of the screen.
  static const double productHeroFraction = 0.66;
  static double productHeroHeight(Size size) =>
      size.height * productHeroFraction;

  /// The 360 hero at the top of the product page, scrolled by [scroll].
  static void productHero(Size size, double scroll, Placement out) {
    out
      ..cx = size.width / 2
      ..cy = size.height * 0.36 - scroll
      ..scale = size.width * 0.86 / Kamra01.width;
  }
}
