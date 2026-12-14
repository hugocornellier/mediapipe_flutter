import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/holistic_landmarker/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("counts a person's face, pose and hand landmarks", () async {
    final lines = await capturePrints(
      () => trackPerson(VisionImage.fromFile(facePhoto)),
    );
    expect(lines, [
      'Face: 478 landmarks',
      'Pose: 33 landmarks',
      // A portrait: the hands are out of the picture.
      'Left hand: 0 landmarks',
      'Right hand: 0 landmarks',
    ]);
  });
}
