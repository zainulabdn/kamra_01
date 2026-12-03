import 'package:flutter_test/flutter_test.dart';
import 'package:kamra_01/motion/haptics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ticks are rate limited, toggles and confirms are not', () {
    final played = <String>[];
    var clock = 1000;
    Haptics.now = () => clock;
    Haptics.onPlay = played.add;
    addTearDown(() {
      Haptics.onPlay = null;
      Haptics.now = () => DateTime.now().millisecondsSinceEpoch;
    });

    // A fast spin: a detent every 10 ms for 200 ms.
    for (var i = 0; i < 20; i++) {
      Haptics.tick();
      clock += 10;
    }
    final ticks = played.where((k) => k == 'tick').length;
    expect(ticks, inInclusiveRange(2, 3), reason: 'about one per 80 ms');

    played.clear();
    clock += 500;
    Haptics.tick();
    Haptics.toggle();
    Haptics.toggle();
    Haptics.confirm();
    expect(played, ['tick', 'toggle', 'toggle', 'confirm']);
  });
}
