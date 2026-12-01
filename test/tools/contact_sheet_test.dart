// Developer tool, not a check: renders the camera from many angles into PNG
// contact sheets so draw-order mistakes can be spotted without a device.
//
//   KAMRA_SHEET_DIR=/some/folder flutter test test/tools/contact_sheet_test.dart
//
// Skipped unless KAMRA_SHEET_DIR is set. Optional:
//   KAMRA_SHEET_TILE=600                  tile size in pixels (default 420)
//   KAMRA_SHEET=boot | lcd | home | exploded | focus
//   KAMRA_SHEET_POSES="0,10,0;30,10,0.5"  render only these poses
//                                         (yaw deg, pitch deg, explode)
//                                         into custom.png

import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/engine/lcd.dart';
import 'package:flutter/foundation.dart';
import 'package:kamra_01/features/boot/boot_sequence.dart';
import 'package:kamra_01/features/home/home_scene.dart';
import 'package:kamra_01/features/focus_field/focus_scene.dart';
import 'package:kamra_01/features/product/exploded_view.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/renderer.dart';

typedef _Pose = ({double yaw, double pitch, double explode});

void main() {
  final dir = Platform.environment['KAMRA_SHEET_DIR'];
  final tile = double.parse(Platform.environment['KAMRA_SHEET_TILE'] ?? '420');

  testWidgets('contact sheets', (tester) async {
    final renderer = SceneRenderer(buildKamra01());

    Future<void> sheet(String name, int columns, List<_Pose> poses) async {
      final rows = (poses.length / columns).ceil();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, columns * tile, rows * tile),
        Paint()..color = const Color(0xFF0A0A0B),
      );
      for (var i = 0; i < poses.length; i++) {
        final p = poses[i];
        canvas
          ..save()
          ..translate((i % columns) * tile, (i ~/ columns) * tile)
          ..clipRect(Rect.fromLTWH(0, 0, tile, tile));
        renderer
          ..update(
            yaw: p.yaw * degrees,
            pitch: p.pitch * degrees,
            explode: p.explode,
            cx: tile / 2,
            cy: tile / 2,
            scale: tile * 0.74 / Kamra01.width * lerpDouble(1, 0.52, p.explode),
            pivotZ: lerpDouble(
              Kamra01.pivotRest,
              Kamra01.pivotExploded,
              p.explode,
            ),
            distance: lerpDouble(460, 760, p.explode),
          )
          ..draw(canvas);
        canvas.restore();
      }
      final image = await recorder.endRecording().toImage(
        (columns * tile).round(),
        (rows * tile).round(),
      );
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    // Any drawing, tiled: [draw] paints tile [i] into a [w] x [h] box.
    Future<void> tiles(
      String name,
      int columns,
      int count,
      double w,
      double h,
      void Function(Canvas canvas, int i) draw,
    ) async {
      final rows = (count / columns).ceil();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, columns * w, rows * h),
        Paint()..color = KColors.ink,
      );
      for (var i = 0; i < count; i++) {
        canvas
          ..save()
          ..translate((i % columns) * w, (i ~/ columns) * h)
          ..clipRect(Rect.fromLTWH(0, 0, w, h));
        draw(canvas, i);
        canvas.restore();
      }
      final image = await recorder.endRecording().toImage(
        (columns * w).round(),
        (rows * h).round(),
      );
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    final which = Platform.environment['KAMRA_SHEET'];
    if (which == 'boot') {
      // The boot, stepped at 60 fps, sampled every 0.2 s.
      final boot = BootSequence(KamraEngine(wordmark: Brand.name))..reset();
      final layer = Paint();
      final alphas = [
        for (var i = 0; i <= 32; i++)
          Color.fromARGB((255 * i / 32).round(), 255, 255, 255),
      ];
      const w = 390.0, h = 700.0;
      await tester.runAsync(
        () => tiles('boot', 6, 12, w, h, (canvas, i) {
          final until = i == 11 ? BootSequence.duration : 0.1 + i * 0.21;
          while (boot.time < until) {
            boot.advance(1 / 60);
          }
          boot.paint(canvas, const Size(w, h), layer, alphas);
        }),
      );
      return;
    }
    if (which == 'home') {
      // The Home scene at five pager positions and two moments.
      final engine = KamraEngine(wordmark: Brand.name);
      engine.hero
        ..yaw = BootSequence.yaw
        ..pitch = BootSequence.pitch;
      final page = ValueNotifier(0.0), time = ValueNotifier(0.0);
      final painter = HomeScenePainter(engine: engine, page: page, time: time);
      const w = 390.0, h = 700.0;
      const pages = [0.0, 0.5, 1.0, 1.0, 1.5, 2.0];
      await tester.runAsync(
        () => tiles('home', 6, 6, w, h, (canvas, i) {
          page.value = pages[i];
          time.value = i == 3 ? 3.5 : 0;
          painter.paint(canvas, const Size(w, h));
        }),
      );
      return;
    }
    if (which == 'exploded') {
      // The scrubbed exploded view at eleven progress values.
      final view = ExplodedView(KamraEngine(wordmark: Brand.name));
      const w = 402.0, h = 874.0;
      await tester.runAsync(
        () => tiles('exploded', 6, 12, w, h, (canvas, i) {
          view.paint(canvas, const Size(w, h), (i / 11).clamp(0, 1), 0);
        }),
      );
      return;
    }
    if (which == 'focus') {
      // The focus field at several apertures and focus distances.
      final painter = FocusFieldPainter(FocusScene());
      final state = FocusFieldState();
      const w = 402.0, h = 520.0;
      // (stop, focus ruler position)
      const settings = [
        (0.0, 1.0),
        (0.0, 0.52),
        (0.0, 0.18),
        (0.0, 0.0),
        (3.0, 0.52),
        (7.0, 0.52),
      ];
      await tester.runAsync(
        () => tiles('focus', 6, settings.length, w, h, (canvas, i) {
          state
            ..stop = settings[i].$1
            ..focus = settings[i].$2;
          painter.paint(canvas, const Size(w, h), state);
        }),
      );
      return;
    }
    if (which == 'lcd') {
      const lines = [
        'KAMRA 01',
        'ABCDEFGHIJKLM',
        'NOPQRSTUVWXYZ',
        '0123456789',
        'f/1.4  045\u00B0  12:30',
        '01 / 03   - + = _',
      ];
      final font = LcdFont.of(44);
      final lit = Paint()..color = KColors.paper;
      final ghost = Paint()..color = KColors.paper.withValues(alpha: 0.08);
      await tester.runAsync(
        () => tiles('lcd', 1, lines.length, 620, 70, (canvas, i) {
          font.paint(
            canvas,
            14,
            13,
            LcdBuffer.text(lines[i]),
            i == 0 ? (Paint()..color = KColors.amber) : lit,
            ghost: ghost,
            letters: i < 3,
          );
        }),
      );
      return;
    }

    final custom = Platform.environment['KAMRA_SHEET_POSES'];
    if (custom != null) {
      final poses = [
        for (final p in custom.split(';'))
          if (p.split(',').map(double.parse).toList() case [
            final yaw,
            final pitch,
            final explode,
          ])
            (yaw: yaw, pitch: pitch, explode: explode),
      ];
      await tester.runAsync(
        () => sheet('custom', poses.length < 4 ? poses.length : 4, poses),
      );
      return;
    }

    await tester.runAsync(() async {
      await sheet('turn', 6, [
        for (var yaw = 0.0; yaw < 360; yaw += 15)
          (yaw: yaw, pitch: 10, explode: 0),
      ]);
      await sheet('pitch', 6, [
        for (final pitch in [-25.0, 25.0])
          for (var yaw = 0.0; yaw < 360; yaw += 30)
            (yaw: yaw, pitch: pitch, explode: 0),
      ]);
      await sheet('explode', 6, [
        for (final explode in [0.12, 0.3, 0.6, 1.0])
          for (final yaw in [-55.0, -30.0, 30.0, 55.0, 90.0, 140.0])
            (yaw: yaw, pitch: 14, explode: explode),
      ]);
    });
  }, skip: dir == null);
}
