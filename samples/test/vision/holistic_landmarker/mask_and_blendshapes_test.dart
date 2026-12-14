import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/holistic_landmarker/mask_and_blendshapes.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("measures the person's mask and finds an expression", () async {
    final lines = await capturePrints(
      () => describePerson(VisionImage.fromFile(facePhoto)),
    );
    expect(lines, hasLength(2));
    expect(lines.first, startsWith('The person covers '));
    // A portrait: a large share of the frame, not all of it.
    expect(numberAfter(lines.first, 'covers'), inInclusiveRange(20, 80));
    expect(lines.last, matches(RegExp(r'^Strongest expression: [a-zA-Z_]+$')));
  });
}
