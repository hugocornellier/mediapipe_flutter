import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/object_detector/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the dog', () async {
    final lines = await capturePrints(
      () => detectObjects(VisionImage.fromFile(dogPhoto)),
    );
    expect(lines, contains(matches(RegExp(r'^dog at \d+,\d+$'))));
    expect(lines.length, inInclusiveRange(1, 5));
  });
}
