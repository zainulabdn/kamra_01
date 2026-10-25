// Developer tool, not a check: draws the app icon and the launch-screen
// wordmark with the app's own code (the 3D renderer and the LCD font) and
// writes them into the iOS and Android platform folders.
//
//   KAMRA_BRAND=1 flutter test test/tools/brand_assets_test.dart
//
// Skipped unless KAMRA_BRAND is set. KAMRA_BRAND_DIR=/some/folder writes
// everything there instead of into the platform folders (for a look first).

import 'dart:io';
import 'dart:typed_data';

import 'dart:ui' as ui;
import 'dart:ui'
    show
        Canvas,
        Color,
        ColorFilter,
        Image,
        ImageByteFormat,
        Offset,
        Paint,
        PictureRecorder,
        RRect,
        Radius,
        Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/app/tokens.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/engine/math3d.dart';
import 'package:kamra_01/engine/mesh.dart';
import 'package:kamra_01/engine/renderer.dart';
import 'package:kamra_01/features/boot/splash.dart';

void main() {
  final run =
      Platform.environment['KAMRA_BRAND'] != null ||
      Platform.environment['KAMRA_BRAND_DIR'] != null;
  final outDir = Platform.environment['KAMRA_BRAND_DIR'];

  testWidgets('brand assets', (tester) async {
    final engine = KamraEngine(wordmark: Brand.name, points: 10);

    Future<void> write(String path, Image image, {bool opaque = false}) async {
      final List<int> bytes;
      if (opaque) {
        // The App Store wants the main icon without an alpha channel.
        final rgba = await image.toByteData(format: ImageByteFormat.rawRgba);
        bytes = encodeRgbPng(image.width, image.height, rgba!);
      } else {
        final png = await image.toByteData(format: ImageByteFormat.png);
        bytes = png!.buffer.asUint8List();
      }
      final target = outDir == null ? path : '$outDir/${path.split('/').last}';
      File(target)
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }

    Future<Image> draw(
      int w,
      int h,
      void Function(Canvas canvas, double w, double h) paint,
    ) {
      final recorder = PictureRecorder();
      paint(Canvas(recorder), w.toDouble(), h.toDouble());
      return recorder.endRecording().toImage(w, h);
    }

    await tester.runAsync(() async {
      // --- App icon --------------------------------------------------------
      const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      await write(
        '$ios/Icon-1024.png',
        await draw(1024, 1024, (c, w, h) => paintIcon(c, w, engine.renderer)),
        opaque: true,
      );
      await write(
        '$ios/Icon-1024-dark.png',
        await draw(
          1024,
          1024,
          (c, w, h) => paintIcon(c, w, engine.renderer, dark: true),
        ),
      );
      await write(
        '$ios/Icon-1024-tinted.png',
        await draw(
          1024,
          1024,
          (c, w, h) => paintIcon(c, w, engine.renderer, tinted: true),
        ),
      );
      const android = {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      };
      for (final MapEntry(key: name, value: size) in android.entries) {
        await write(
          'android/app/src/main/res/mipmap-$name/ic_launcher.png',
          await draw(size, size, (c, w, h) {
            // Android shows the square as is: round its corners like the
            // launcher would.
            c.clipRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(0, 0, w, w),
                Radius.circular(w * 0.22),
              ),
            );
            paintIcon(c, w, engine.renderer);
          }),
        );
      }

      if (outDir != null) {
        // How it reads on a home screen: 180, 120 and 60 pixels.
        await write(
          'icon-sizes.png',
          await draw(400, 200, (c, w, h) {
            c.drawRect(
              Rect.fromLTWH(0, 0, w, h),
              Paint()..color = const Color(0xFF6E7F99),
            );
            var x = 10.0;
            for (final s in [180.0, 120.0, 60.0]) {
              c
                ..save()
                ..translate(x, 10)
                ..clipRRect(
                  RRect.fromRectAndRadius(
                    Rect.fromLTWH(0, 0, s, s),
                    Radius.circular(s * 0.225),
                  ),
                );
              paintIcon(c, s, engine.renderer);
              c.restore();
              x += s + 10;
            }
          }),
        );
      }

      // --- Launch-screen wordmark -----------------------------------------
      // Drawn exactly as the splash in the app draws it, on a transparent
      // background (the storyboard supplies the ink).
      const launch = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
      for (final (suffix, scale) in [('', 1.0), ('@2x', 2.0), ('@3x', 3.0)]) {
        // Wide enough for the largest phone at this scale.
        final width =
            (SplashMark.maxPhoneWidth * SplashMark.widthFraction * scale)
                .ceil();
        final size = SplashMark.sizeFor(width.toDouble());
        await write(
          '$launch/LaunchImage$suffix.png',
          await draw(
            width,
            size.height.ceil(),
            (c, w, h) => SplashMark.paint(c, Offset.zero, w),
          ),
        );
      }
    });
  }, skip: !run);
}

/// The icon: the lens seen almost head-on, drawn by the 3D renderer, on ink.
void paintIcon(
  Canvas canvas,
  double size,
  SceneRenderer renderer, {
  bool dark = false,
  bool tinted = false,
}) {
  final rect = Rect.fromLTWH(0, 0, size, size);
  // The dark and tinted variants are the lens alone: iOS puts its own dark
  // background behind them.
  if (!dark && !tinted) {
    canvas
      ..drawRect(rect, Paint()..color = const Color(0xFF0A0A0B))
      // A soft pool of light behind the lens.
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(size * 0.5, size * 0.5),
            size * 0.56,
            [const Color(0xFF3A3A41), const Color(0xFF0A0A0B)],
          ),
      );
  }
  final visible = Uint8List.fromList(renderer.visible);
  for (var i = 0; i < renderer.model.parts.length; i++) {
    final p = renderer.model.parts[i];
    renderer.visible[i] = p.role != Role.solid && p.name != 'throat' ? 1 : 0;
  }
  // Nearly head-on, turned just enough for the barrel to show that it is
  // solid, and nudged so the face and the barrel together sit centred.
  renderer.update(
    yaw: 9 * degrees,
    pitch: 9 * degrees,
    cx: size * 0.53,
    cy: size * 0.53,
    scale: size * 0.0138,
    pivotX: Kamra01.lensX,
    pivotY: Kamra01.lensY,
    pivotZ: 34,
    distance: 520,
  );
  if (tinted) {
    // The system tints a grey-scale icon: draw the lens in grey.
    canvas.saveLayer(
      rect,
      Paint()
        ..colorFilter = const ColorFilter.matrix([
          0.30, 0.59, 0.11, 0, 0, //
          0.30, 0.59, 0.11, 0, 0, //
          0.30, 0.59, 0.11, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
    );
    renderer.draw(canvas);
    canvas.restore();
  } else {
    renderer.draw(canvas);
  }
  renderer.visible.setAll(0, visible);
}

/// A minimal PNG encoder for an opaque picture (colour type 2, 8 bits).
List<int> encodeRgbPng(int width, int height, ByteData rgba) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // no filter
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      raw
        ..addByte(rgba.getUint8(i))
        ..addByte(rgba.getUint8(i + 1))
        ..addByte(rgba.getUint8(i + 2));
    }
  }
  final out = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc32(body)));
  }

  chunk('IHDR', [..._u32(width), ..._u32(height), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibCodec(level: 9).encode(raw.takeBytes()));
  chunk('IEND', const []);
  return out.takeBytes();
}

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final b in bytes) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
