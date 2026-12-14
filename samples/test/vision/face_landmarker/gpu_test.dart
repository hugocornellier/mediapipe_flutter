import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/face_landmarker/gpu.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the face on the GPU, or on the CPU without one', () async {
    final lines = await capturePrints(
      () => countFacesFast(VisionImage.fromFile(facePhoto)),
    );
    expect(lines, [matches(RegExp(r'^Faces found on the (cpu|gpu): 1$'))]);
  });
}
