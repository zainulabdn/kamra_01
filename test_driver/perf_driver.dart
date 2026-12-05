// Runs integration_test/perf_test.dart and writes the frame-time summary of
// each scene to build/perf_summary.json:
//
//   flutter drive --profile -d <device> \
//     --driver test_driver/perf_driver.dart \
//     --target integration_test/perf_test.dart
//
// Use --profile on a real phone for numbers worth quoting. The iOS
// simulator only runs debug builds, which are much slower.

import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    final file = File('build/perf_summary.json')..createSync(recursive: true);
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  },
);
