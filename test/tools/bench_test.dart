// Developer tool: what each moving part costs the CPU per frame.
//
//   KAMRA_BENCH=1 flutter test test/tools/bench_test.dart
//
// This runs in the Dart VM in JIT mode on the development machine, so it
// shows the order of magnitude only. Real numbers come from a profile build
// on a phone (see test_driver/perf_driver.dart).

import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/engine/camera_model.dart';
import 'package:kamra_01/engine/engine.dart';
import 'package:kamra_01/features/focus_field/focus_scene.dart';

void main() {
  test('per-frame CPU cost', () {
    final engine = KamraEngine(wordmark: 'KAMRA');
    final r = engine.renderer, cloud = engine.cloud;
    final focus = FocusFieldPainter(FocusScene());
    final state = FocusFieldState();

    double time(int frames, void Function(int i) frame) {
      for (var i = 0; i < frames ~/ 2; i++) {
        frame(i); // warm up
      }
      final sw = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        frame(i);
      }
      return sw.elapsedMicroseconds / frames;
    }

    final solid = time(4000, (i) {
      r.update(yaw: i * 0.01, pitch: 0.2, cx: 200, cy: 400, scale: 2.2);
    });
    final exploded = time(4000, (i) {
      r.update(
        yaw: i * 0.01,
        pitch: 0.2,
        explode: 1,
        cx: 200,
        cy: 400,
        scale: 1.6,
        pivotZ: Kamra01.pivotExploded,
      );
    });
    final points = time(1000, (i) {
      cloud
        ..poseProduct(yaw: i * 0.01, pitch: 0.2, pivotZ: Kamra01.pivotRest)
        ..project(cx: 200, cy: 400, scale: 2.2, shape: cloud.product);
    });
    final bokeh = time(2000, (i) {
      state.stop = (i % 8).toDouble();
      final recorder = PictureRecorder();
      focus.paint(Canvas(recorder), const Size(402, 520), state);
      recorder.endRecording().dispose();
    });
    // ignore: avoid_print
    print(
      'KAMRA bench (JIT, ${Platform.operatingSystem}):\n'
      '  solid camera update   ${solid.toStringAsFixed(0)} us '
      '(${engine.model.triangleCount} triangles, '
      '${engine.model.vertexCount} vertices)\n'
      '  exploded update       ${exploded.toStringAsFixed(0)} us\n'
      '  point cloud pose+sort ${points.toStringAsFixed(0)} us '
      '(${cloud.count} points)\n'
      '  focus field paint     ${bokeh.toStringAsFixed(0)} us '
      '(${FocusScene().pointCount} points)',
    );
  }, skip: Platform.environment['KAMRA_BENCH'] == null);
}
