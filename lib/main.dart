import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/scope.dart';
import 'app/theme.dart';
import 'app/tokens.dart';
import 'debug/hud.dart';
import 'debug/launch_flags.dart';
import 'engine/engine.dart';
import 'features/boot/boot_screen.dart';
import 'features/boot/boot_sequence.dart';
import 'features/debug_engine/engine_debug_screen.dart';
import 'features/home/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  final engine = KamraEngine(wordmark: Brand.name);
  engine.hudVisible.value = kShowHud;
  // Screenshot helpers: start in a given finish, with a given lens.
  engine.lens.value = kStartLens;
  if (kStartFinish != 0) {
    engine
      ..finish.value = kStartFinish
      ..paintFinish(kStartFinish, kStartFinish, 1);
  }
  runApp(KamraApp(engine: engine));
}

class KamraApp extends StatelessWidget {
  const KamraApp({
    super.key,
    required this.engine,
    this.skipBoot = false,
    this.home,
  });

  final KamraEngine engine;

  /// Start on the first screen without playing the boot (tests).
  final bool skipBoot;

  /// Replaces Home as the screen after the boot (tests and debugging).
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return KamraScope(
      engine: engine,
      child: MaterialApp(
        title: Brand.product,
        debugShowCheckedModeBanner: false,
        theme: buildKamraTheme(),
        // The HUD floats above every screen.
        builder: (context, child) => Stack(
          children: [
            child!,
            const SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: EdgeInsets.only(top: 64, right: KSpace.m),
                  child: HudOverlay(),
                ),
              ),
            ),
          ],
        ),
        home: RootScreen(skipBoot: skipBoot, home: home),
      ),
    );
  }
}

/// Plays the boot once, then shows the first screen.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key, this.skipBoot = false, this.home});

  final bool skipBoot;
  final Widget? home;

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  late bool _booted = widget.skipBoot || kFixedPose.isNotEmpty;

  bool _heroPlaced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With reduced motion there is no boot: straight to the first screen.
    if (MediaQuery.disableAnimationsOf(context)) _booted = true;
    if (_booted && !_heroPlaced) {
      // No boot to do it: start the hero where the boot would have left it.
      _heroPlaced = true;
      KamraScope.of(context).hero
        ..yaw = BootSequence.yaw
        ..pitch = BootSequence.pitch
        ..explode = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_booted) {
      return BootScreen(onDone: () => setState(() => _booted = true));
    }
    // The engine test bench replaces Home when a pose is frozen for
    // screenshots. Home picks the camera up exactly where the boot left it.
    if (kFixedPose.isNotEmpty) return const EngineDebugScreen();
    return widget.home ?? const HomeScreen();
  }
}
