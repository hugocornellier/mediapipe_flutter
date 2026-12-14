import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/pose_landmarker/segmentation_masks.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("measures the one person's mask", () async {
    final lines = await capturePrints(
      () => measurePeople(VisionImage.fromFile(posePhoto)),
    );
    expect(lines, [startsWith('Person 0 covers ')]);
    expect(numberAfter(lines.single, 'covers'), inInclusiveRange(3, 60));
  });
}
