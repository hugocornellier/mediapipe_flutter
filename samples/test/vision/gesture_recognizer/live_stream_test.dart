import 'package:flutter_test/flutter_test.dart';

import '../../../vision/gesture_recognizer/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('recognizes a thumbs-up in live frames', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(
      () => recognizeGesturesLive(frames(hand)),
    );
    final gestures = lines.where((l) => l.contains(' ms: ')).toList();
    expect(gestures, isNotEmpty);
    for (final line in gestures) {
      expect(line, matches(RegExp(r'^\d+ ms: Thumb_Up \(')));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(gestures.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
