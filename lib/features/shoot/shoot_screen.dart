import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/lcd_text.dart';
import '../../app/pills.dart';
import '../../app/scope.dart';
import '../../app/tokens.dart';
import '../../engine/camera_model.dart';
import '../../engine/lcd.dart';
import '../../motion/haptics.dart';
import '../../motion/reveal.dart';
import '../../store/roll.dart';
import '../roll/roll_screen.dart';
import 'stop_dial.dart';
import 'street_scene.dart';

/// Opens Shoot mode.
class ShootRoute extends PageRouteBuilder<void> {
  ShootRoute()
    : super(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (context, animation, secondary) => const ShootScreen(),
        transitionsBuilder: riseTransition,
      );
}

class _Repaint extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// The camera, switched on. Point it at the street (drag), tap a light to
/// focus on it, set the aperture, shutter and ISO, and press the shutter.
/// Every frame goes on the roll as the settings it was taken with.
class ShootScreen extends StatefulWidget {
  const ShootScreen({super.key});

  static const Key viewfinderKey = ValueKey('viewfinder');

  /// Key of the repaint boundary around the street (used by tests).
  static const Key sceneKey = ValueKey('viewfinder-scene');
  static const Key shutterKey = ValueKey('shutter');

  @override
  State<ShootScreen> createState() => ShootScreenState();
}

class ShootScreenState extends State<ShootScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final LiveFrame _frame = LiveFrame();
  final _Repaint _view = _Repaint();
  late final StreetPainter _street = StreetPainter(kStreet);
  late final StreetPainter _thumb = StreetPainter(kStreet);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  // Dial positions, as doubles so LCD digits can follow them.
  final ValueNotifier<double> _aperture = ValueNotifier(0);
  final ValueNotifier<double> _shutter = ValueNotifier(6);
  final ValueNotifier<double> _iso = ValueNotifier(5);
  final ValueNotifier<double> _focusShown = ValueNotifier(4);
  final ValueNotifier<double> _error = ValueNotifier(0);
  List<double> _apertures = Exposure.apertures;

  // Focus moves smoothly toward where you tapped, in dioptres.
  double _focusNow = 1 / 4, _focusTo = 1 / 4;
  Offset? _focusAt;
  double _focusAge = 99;

  late final AnimationController _iris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  Shot? _flying;
  Rect _viewRect = Rect.zero;
  final GlobalKey _stackKey = GlobalKey(), _thumbKey = GlobalKey();
  bool _reduceMotion = false;
  late final _engine = KamraScope.of(context);

  @visibleForTesting
  LiveFrame get frame => _frame;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_apertures == Exposure.apertures) _setLens(_engine.lens.value);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _iris.dispose();
    _fly.dispose();
    _view.dispose();
    _aperture.dispose();
    _shutter.dispose();
    _iso.dispose();
    _focusShown.dispose();
    _error.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    _frame
      ..time += dt
      ..seed += 1;
    _focusNow += (_focusTo - _focusNow) * (1 - math.exp(-dt * 14));
    _frame.focus = 1 / _focusNow;
    _focusShown.value = _frame.focus;
    _focusAge += dt;
    _view.fire();
  }

  void _apply() {
    _frame
      ..fNumber = _apertures[_aperture.value.round()]
      ..shutter = Exposure.shutters[_shutter.value.round()]
      ..iso = Exposure.isos[_iso.value.round()];
    _error.value = Exposure.error(_frame.fNumber, _frame.shutter, _frame.iso);
    _view.fire();
  }

  /// Fits the lens [lens]: its widest aperture limits the dial.
  void _setLens(int lens) {
    final keep = _frame.fNumber;
    _frame.lens = lens;
    _apertures = Exposure.aperturesFor(lens);
    var i = _apertures.indexWhere((f) => f >= keep - 1e-9);
    if (i < 0) i = _apertures.length - 1;
    _aperture.value = i.toDouble();
    _apply();
  }

  void _cycleLens() {
    final next = (_engine.lens.value + 1) % kLenses.length;
    _engine.lens.value = next;
    Haptics.toggle();
    setState(() => _setLens(next));
  }

  void _cycleLook() {
    Haptics.toggle();
    setState(() => _frame.look = (_frame.look + 1) % 3);
    _view.fire();
  }

  void _focusOn(Offset local) {
    final depth = kStreet.depthNear(
      _frame,
      Offset.zero & _viewRect.size,
      local,
    );
    _focusAt = local;
    _focusAge = 0;
    if (depth != null) {
      _focusTo = 1 / depth;
      if (_reduceMotion) _focusNow = _focusTo;
    }
    Haptics.tick();
  }

  void _pan(Offset delta) {
    final fp = StreetPainter.focalPixels(_frame.lens, _viewRect.width);
    if (fp <= 0) return;
    _frame
      ..panX = (_frame.panX - delta.dx / fp).clamp(-0.45, 0.45)
      ..panY = (_frame.panY + delta.dy / fp).clamp(-0.22, 0.3);
    _view.fire();
  }

  void _press() {
    final roll = _engine.roll;
    if (roll.full) return;
    Haptics.shutter();
    final shot = roll.take(ShotSettings.of(_frame));
    if (shot == null || _reduceMotion) return;
    _iris.forward(from: 0);
    _flying = shot;
    _fly.forward(from: 0);
  }

  Rect _rectOf(GlobalKey key) {
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (stack == null || box == null) return Rect.zero;
    return stack.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  static String _spokenShutter(int i) {
    final t = Exposure.shutters[i];
    return t >= 1 ? '${t.round()} second' : '1/${(1 / t).round()} second';
  }

  void _writeAperture(LcdBuffer b, double i) => Exposure.writeAperture(
    b,
    _apertures[i.round().clamp(0, _apertures.length - 1)],
  );

  static void _writeShutter(LcdBuffer b, double i) =>
      Exposure.writeShutter(b, Exposure.shutters[i.round()]);

  static void _writeIso(LcdBuffer b, double i) => b
    ..addText('ISO')
    ..addInt(Exposure.isos[i.round()]);

  static void _writeFocus(LcdBuffer b, double metres) {
    if (metres >= 99) {
      b.addText('INF');
      return;
    }
    final whole = metres.floor();
    b
      ..addInt(whole)
      ..addText('.')
      ..addInt(((metres - whole) * 10).floor().clamp(0, 9))
      ..addText('M');
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    return Material(
      color: KColors.ink,
      child: Stack(
        key: _stackKey,
        children: [
          Column(
            children: [
              SizedBox(height: inset.top + KSpace.xs),
              Padding(
                padding: const EdgeInsets.only(left: KSpace.s, right: KSpace.l),
                child: Row(
                  children: [
                    BackChevron(
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const DecodeText(
                      'SHOOT',
                      style: KType.label,
                      delay: Duration(milliseconds: 160),
                    ),
                    const Spacer(),
                    _RollPill(onTap: _openRoll),
                  ],
                ),
              ),
              const SizedBox(height: KSpace.s),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    // The largest upright 2:3 frame that fits.
                    var w = c.maxWidth - 2 * KSpace.m;
                    var h = w * 1.5;
                    if (h > c.maxHeight) {
                      h = c.maxHeight;
                      w = h / 1.5;
                    }
                    _viewRect = Rect.fromLTWH(0, 0, w, h);
                    return Center(child: _viewfinder(w, h));
                  },
                ),
              ),
              const SizedBox(height: KSpace.s),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KSpace.l),
                child: Column(
                  children: [
                    StopDial(
                      label: 'APERTURE',
                      count: _apertures.length,
                      index: _aperture,
                      format: _writeAperture,
                      spoken: (i) => 'f/${_apertures[i]}',
                      onChanged: (i) {
                        _aperture.value = i.toDouble();
                        _apply();
                      },
                    ),
                    StopDial(
                      label: 'SHUTTER',
                      count: Exposure.shutters.length,
                      index: _shutter,
                      format: _writeShutter,
                      spoken: _spokenShutter,
                      onChanged: (i) {
                        _shutter.value = i.toDouble();
                        _apply();
                      },
                    ),
                    StopDial(
                      label: 'ISO',
                      count: Exposure.isos.length,
                      index: _iso,
                      format: _writeIso,
                      spoken: (i) => 'ISO ${Exposure.isos[i]}',
                      onChanged: (i) {
                        _iso.value = i.toDouble();
                        _apply();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KSpace.s),
              _controls(),
              SizedBox(height: inset.bottom + KSpace.s),
            ],
          ),
          // The frame flying from the viewfinder to the roll.
          IgnorePointer(
            child: CustomPaint(
              size: Size.infinite,
              painter: _FlyPainter(
                animation: _fly,
                painter: _thumb,
                shot: () => _flying,
                from: () {
                  final vf = _rectOf(_vfKey);
                  return vf;
                },
                to: () => _rectOf(_thumbKey),
              ),
            ),
          ),
        ],
      ),
    );
  }

  final GlobalKey _vfKey = GlobalKey();

  void _openRoll() => Navigator.of(context).push(RollRoute());

  Widget _viewfinder(double w, double h) {
    return SizedBox(
      key: _vfKey,
      width: w,
      height: h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'Viewfinder. Drag to aim, tap a light to focus on it.',
              child: GestureDetector(
                key: ShootScreen.viewfinderKey,
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _focusOn(d.localPosition),
                onPanUpdate: (d) => _pan(d.delta),
                child: RepaintBoundary(
                  key: ShootScreen.sceneKey,
                  child: CustomPaint(
                    painter: _ViewfinderPainter(_street, _frame, _view),
                    foregroundPainter: _OverlayPainter(this),
                  ),
                ),
              ),
            ),
            // Settings along the top of the frame, like a camera's finder.
            Positioned(
              left: KSpace.s,
              right: KSpace.s,
              top: KSpace.s,
              child: IgnorePointer(
                child: Row(
                  children: [
                    LcdValue(
                      value: _aperture,
                      format: _writeAperture,
                      cells: 4,
                      height: 11,
                    ),
                    const SizedBox(width: KSpace.s),
                    LcdValue(
                      value: _shutter,
                      format: _writeShutter,
                      cells: 6,
                      height: 11,
                    ),
                    const SizedBox(width: KSpace.s),
                    LcdValue(
                      value: _iso,
                      format: _writeIso,
                      cells: 7,
                      height: 11,
                    ),
                    const Spacer(),
                    LcdValue(
                      key: const ValueKey('focus-distance'),
                      value: _focusShown,
                      format: _writeFocus,
                      cells: 5,
                      height: 11,
                      color: KColors.amber,
                    ),
                  ],
                ),
              ),
            ),
            IgnorePointer(child: CustomPaint(painter: _IrisPainter(_iris))),
          ],
        ),
      ),
    );
  }

  Widget _controls() {
    final roll = _engine.roll;
    return SizedBox(
      height: 84,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: KSpace.l),
        child: ListenableBuilder(
          listenable: roll,
          builder: (context, _) => Row(
            children: [
              // The last frame, drawn live; tap for the roll.
              Semantics(
                button: true,
                label: 'Roll, ${roll.count} of ${Roll.length} frames',
                excludeSemantics: true,
                child: GestureDetector(
                  key: const ValueKey('roll-thumb'),
                  onTap: _openRoll,
                  child: SizedBox(
                    key: _thumbKey,
                    width: 44,
                    height: 66,
                    child: CustomPaint(
                      painter: _ThumbPainter(
                        _thumb,
                        roll.shots.isEmpty ? null : roll.shots.last,
                        _fly,
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              _ShutterButton(enabled: !roll.full, onPressed: _press),
              const Spacer(),
              SizedBox(
                width: 88,
                child: roll.full
                    ? KPill(
                        key: const ValueKey('new-roll'),
                        label: 'New roll',
                        primary: false,
                        onPressed: () {
                          Haptics.confirm();
                          roll.reload();
                        },
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _Chip(
                            key: const ValueKey('lens-chip'),
                            label: 'LENS ${kLenses[_frame.lens].focal}',
                            semantics:
                                'Lens, ${kLenses[_frame.lens].focal} '
                                'millimetre. Double tap to change.',
                            onTap: _cycleLens,
                          ),
                          const SizedBox(height: KSpace.s),
                          _Chip(
                            key: const ValueKey('look-chip'),
                            label: const ['STD', 'MONO', 'WARM'][_frame.look],
                            semantics:
                                'Film look, '
                                '${const ['standard', 'monochrome', 'warm'][_frame.look]}. '
                                'Double tap to change.',
                            onTap: _cycleLook,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  _ViewfinderPainter(this.street, this.frame, Listenable repaint)
    : super(repaint: repaint);

  final StreetPainter street;
  final LiveFrame frame;

  @override
  void paint(Canvas canvas, Size size) =>
      street.paint(canvas, Offset.zero & size, frame);

  @override
  bool shouldRepaint(_ViewfinderPainter old) =>
      old.street != street || old.frame != frame;
}

/// Frame corners, the focus brackets where you tapped, and the exposure
/// meter along the bottom.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter(this.state) : super(repaint: state._view);

  final ShootScreenState state;
  final Paint _corner = Paint()
    ..color = const Color(0xB3EFEAE0)
    ..strokeWidth = 1.2
    ..style = PaintingStyle.stroke;
  final Paint _bracket = Paint()
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;
  final Paint _tick = Paint()..color = const Color(0x99EFEAE0);
  final Paint _needle = Paint()..color = KColors.amber;
  final Path _path = Path();
  static final List<Color> _amber = [
    for (var i = 0; i <= 16; i++) KColors.amber.withValues(alpha: i / 16),
  ];

  void _corners(Canvas canvas, Rect r, double arm, Paint paint) {
    _path
      ..reset()
      ..moveTo(r.left, r.top + arm)
      ..lineTo(r.left, r.top)
      ..lineTo(r.left + arm, r.top)
      ..moveTo(r.right - arm, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + arm)
      ..moveTo(r.right, r.bottom - arm)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.right - arm, r.bottom)
      ..moveTo(r.left + arm, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - arm);
    canvas.drawPath(_path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _corners(canvas, (Offset.zero & size).deflate(10), 14, _corner);
    // Focus brackets: snap in, then fade.
    final at = state._focusAt;
    final age = state._focusAge;
    if (at != null && age < 1.4) {
      final snap = 1 - math.min(1.0, age / 0.18);
      final fade = 1 - math.max(0.0, (age - 0.9) / 0.5);
      final half = 26 + 12 * snap;
      _bracket.color = _amber[(fade * 16).round().clamp(0, 16)];
      _corners(
        canvas,
        Rect.fromCenter(center: at, width: half * 2, height: half * 2),
        8,
        _bracket,
      );
    }
    // The meter: -3 to +3 stops, a needle where the exposure is.
    final cx = size.width / 2, y = size.height - 18, span = 64.0;
    for (var s = -3; s <= 3; s++) {
      final x = cx + s / 3 * span;
      final tall = s == 0 ? 8.0 : 5.0;
      canvas.drawRect(Rect.fromLTWH(x - 0.5, y - tall, 1, tall), _tick);
    }
    final e = state._error.value.clamp(-3.0, 3.0);
    final nx = cx + e / 3 * span;
    _path
      ..reset()
      ..moveTo(nx, y + 2)
      ..lineTo(nx - 4, y + 8)
      ..lineTo(nx + 4, y + 8)
      ..close();
    canvas.drawPath(_path, _needle);
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => old.state != state;
}

/// Nine blades closing over the frame and opening again.
class _IrisPainter extends CustomPainter {
  _IrisPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;
  final Path _path = Path()..fillType = PathFillType.evenOdd;
  final Paint _ink = Paint()..color = KColors.ink;
  final Paint _edge = Paint()
    ..color = KColors.graphite
    ..strokeWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    if (t <= 0 || t >= 1) return;
    // Closed by 40%, held, open again by the end.
    final open = t < 0.4 ? 1 - t / 0.4 : (t < 0.55 ? 0.0 : (t - 0.55) / 0.45);
    final c = size.center(Offset.zero);
    final big = size.longestSide;
    final r = big * 0.75 * open * open;
    final spin = (1 - open) * 0.7;
    _path
      ..reset()
      ..addRect(Offset.zero & size);
    const n = 9;
    for (var k = 0; k < n; k++) {
      final a = spin + k * 2 * math.pi / n;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      if (k == 0) {
        _path.moveTo(p.dx, p.dy);
      } else {
        _path.lineTo(p.dx, p.dy);
      }
    }
    _path.close();
    canvas.drawPath(_path, _ink);
    // Blade edges run out from each corner of the opening.
    for (var k = 0; k < n; k++) {
      final a = spin + k * 2 * math.pi / n;
      final b = spin + (k + 1) * 2 * math.pi / n;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      final q = Offset(c.dx + r * math.cos(b), c.dy + r * math.sin(b));
      final dir = q - p;
      final len = dir.distance;
      if (len < 1e-3) continue;
      canvas.drawLine(p, p - dir / len * big, _edge);
    }
  }

  @override
  bool shouldRepaint(_IrisPainter old) => old.animation != animation;
}

/// The frame just taken, shrinking from the viewfinder into the roll.
class _FlyPainter extends CustomPainter {
  _FlyPainter({
    required this.animation,
    required this.painter,
    required this.shot,
    required this.from,
    required this.to,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final StreetPainter painter;
  final Shot? Function() shot;
  final Rect Function() from, to;
  final Paint _border = Paint()
    ..color = KColors.paper
    ..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final s = shot();
    if (t <= 0 || t >= 1 || s == null) return;
    final e = Curves.easeInOutCubic.transform(t);
    final rect = Rect.lerp(from(), to(), e)!;
    if (rect.isEmpty) return;
    painter.paint(canvas, rect, s.settings);
    canvas.drawRect(rect, _border);
  }

  @override
  bool shouldRepaint(_FlyPainter old) => true;
}

/// The last frame on the roll (hidden while a new one is flying in), or an
/// empty frame.
class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.painter, this.shot, this.fly) : super(repaint: fly);

  final StreetPainter painter;
  final Shot? shot;
  final Animation<double> fly;
  final Paint _border = Paint()
    ..color = KColors.hairline
    ..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final flying = fly.value > 0 && fly.value < 1;
    final s = shot;
    if (s != null && !flying) painter.paint(canvas, rect, s.settings);
    canvas.drawRect(rect.deflate(0.5), _border);
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.shot != shot || old.painter != painter;
}

class _ShutterButton extends StatefulWidget {
  const _ShutterButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_ShutterButton> createState() => _ShutterButtonState();
}

class _ShutterButtonState extends State<_ShutterButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.enabled ? 'Take a picture' : 'The roll is full',
      excludeSemantics: true,
      child: GestureDetector(
        key: ShootScreen.shutterKey,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          if (widget.enabled) widget.onPressed();
        },
        child: AnimatedScale(
          scale: _down ? 0.9 : 1,
          duration: const Duration(milliseconds: 90),
          child: SizedBox(
            width: 76,
            height: 76,
            child: CustomPaint(painter: _ShutterPainter(widget.enabled)),
          ),
        ),
      ),
    );
  }
}

class _ShutterPainter extends CustomPainter {
  _ShutterPainter(this.enabled);

  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas
      ..drawCircle(
        c,
        size.width / 2 - 1,
        Paint()
          ..color = KColors.paper.withValues(alpha: enabled ? 0.8 : 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..drawCircle(
        c,
        size.width / 2 - 8,
        Paint()..color = enabled ? KColors.amber : KColors.graphite,
      );
  }

  @override
  bool shouldRepaint(_ShutterPainter old) => old.enabled != enabled;
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.semantics,
    required this.onTap,
  });

  final String label, semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: const ShapeDecoration(
            shape: StadiumBorder(side: BorderSide(color: KColors.hairline)),
          ),
          child: Text(
            label,
            style: KType.label.copyWith(color: KColors.paper, fontSize: 10),
          ),
        ),
      ),
    );
  }
}

/// The frame counter in the top bar: "07/36". Tap for the roll.
class _RollPill extends StatelessWidget {
  const _RollPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final roll = KamraScope.of(context).roll;
    return ListenableBuilder(
      listenable: roll,
      builder: (context, _) => Semantics(
        button: true,
        label: 'Roll, ${roll.count} of ${Roll.length} frames',
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('roll-pill'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: KSpace.m),
            decoration: const ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: KColors.hairline)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('ROLL', style: KType.label.copyWith(color: KColors.paper)),
                const SizedBox(width: KSpace.s),
                LcdText(
                  '${roll.count.toString().padLeft(2, '0')}/${Roll.length}',
                  height: 13,
                  color: KColors.amber,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
