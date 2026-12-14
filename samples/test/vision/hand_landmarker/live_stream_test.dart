import 'package:flutter_test/flutter_test.dart';

import '../../../vision/hand_landmarker/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the right hand in live frames', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(() => findHandsLive(frames(hand)));
    final hands = lines.where((l) => l.contains(' ms: ')).toList();
    expect(hands, isNotEmpty);
    for (final line in hands) {
      expect(line, matches(RegExp(r'^\d+ ms: Right hand, wrist at ')));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(hands.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
