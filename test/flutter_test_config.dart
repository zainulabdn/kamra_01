import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file. Tests normally lay text out with a
/// placeholder font whose letters are all squares, which wraps very
/// differently from the real thing. Loading the app's two fonts makes the
/// layout tests measure what a phone will actually show.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('InstrumentSerif', [
    'InstrumentSerif-Regular.ttf',
    'InstrumentSerif-Italic.ttf',
  ]);
  await load('JetBrainsMono', ['JetBrainsMono.ttf']);
  await testMain();
}
