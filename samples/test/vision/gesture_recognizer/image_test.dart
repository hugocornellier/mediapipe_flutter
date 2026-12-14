import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/gesture_recognizer/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('recognizes a thumbs-up', () async {
    final lines = await capturePrints(
      () => recognizeGestures(VisionImage.fromFile(thumbUpPhoto)),
    );
    expect(lines, [startsWith('Thumb_Up (')]);
    expect(numberAfter(lines.single, '('), greaterThan(0.5));
  });
}
