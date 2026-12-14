import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/pose_landmarker/image.dart';
import '../../harness.dart';

final _nose = RegExp(r'^Nose at ([0-9.]+), ([0-9.]+), visibility ([0-9.]+)$');

void main() {
  setUpSamples();

  test("finds the person's nose", () async {
    final lines = await capturePrints(
      () => findPoses(VisionImage.fromFile(posePhoto)),
    );
    expect(lines, [matches(_nose)]);
    final nose = _nose.firstMatch(lines.single)!;
    // In the frame, in its upper half, and plainly visible.
    expect(double.parse(nose.group(1)!), inInclusiveRange(0, 1));
    expect(double.parse(nose.group(2)!), inInclusiveRange(0, 0.5));
    expect(double.parse(nose.group(3)!), greaterThan(0.5));
  });
}
