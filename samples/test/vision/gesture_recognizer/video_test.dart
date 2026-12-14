import 'package:flutter_test/flutter_test.dart';

import '../../../vision/gesture_recognizer/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('recognizes a thumbs-up in every video frame', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(
      () => recognizeGesturesInVideo(frames(hand)),
    );
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(line, startsWith('${i * 33} ms: Thumb_Up ('));
      expect(numberAfter(line, '('), greaterThan(0.5));
    }
  });
}
