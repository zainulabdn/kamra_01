// Words and blocks that arrive, figures that roll, buttons that give.
//
// Every effect here animates by painting, never by rebuilding. Each one is a
// render object that reads a progress (0 = not there yet, 1 = settled) while
// it paints, and repaints when that changes. The real Text stays in the tree
// the whole time, laid out where it will end up, so screen readers, hit
// testing and the tests see the final words from the first frame: only the
// pixels arrive. At 1 the child paints itself as usual and the effect costs
// nothing.
//
// A progress can come from anything: a route's animation, the Home pager (so
// the words follow your finger), a scrub, or the clock in [OnSight], which
// starts the first time a widget is on screen.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Curves and timings shared by everything that arrives, so the whole app
/// moves as one.
abstract final class Motion {
  /// A quick start and a long, soft landing (an exponential ease-out).
  static const Curve land = Cubic(0.16, 1, 0.3, 1);

  /// A headline rising into place.
  static const Duration line = Duration(milliseconds: 760);

  /// A label typing itself out.
  static const Duration decode = Duration(milliseconds: 620);

  /// A block rising and fading in.
  static const Duration block = Duration(milliseconds: 680);

  /// The gap between things that arrive one after another.
  static const Duration step = Duration(milliseconds: 70);
}

/// [t] rescaled so that [from] reads 0 and [to] reads 1, clamped to 0..1.
double span(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// A progress worked out from other values each time it is read, for
/// effects that follow more than one thing (the Home pager and the intro).
/// It stores nothing: listeners are handed straight to [source].
class Derived implements ValueListenable<double> {
  Derived(this.source, this.compute);

  final Listenable source;
  final double Function() compute;

  @override
  double get value => compute();

  @override
  void addListener(VoidCallback listener) => source.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => source.removeListener(listener);
}

/// How pages arrive: fading in while rising a short way, and leaving the
/// same way in reverse. With reduced motion they only fade.
Widget riseTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) => FadeTransition(
  opacity: animation,
  child: SlideTransition(
    position: MediaQuery.disableAnimationsOf(context)
        ? const AlwaysStoppedAnimation(Offset.zero)
        : animation.drive(_riseTween),
    child: child,
  ),
);

final Animatable<Offset> _riseTween = Tween(
  begin: const Offset(0, 0.04),
  end: Offset.zero,
).chain(CurveTween(curve: Motion.land));
