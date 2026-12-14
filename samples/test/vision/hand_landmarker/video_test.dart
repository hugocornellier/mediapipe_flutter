import 'package:flutter_test/flutter_test.dart';

import '../../../vision/hand_landmarker/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the right hand in every video frame', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(() => findHandsInVideo(frames(hand)));
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(line, startsWith('${i * 33} ms: Right hand, wrist at '));
    }
  });
}
