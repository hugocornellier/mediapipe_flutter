import 'package:flutter_test/flutter_test.dart';

import '../../../vision/pose_landmarker/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("finds the person's nose in every video frame", () async {
    final person = await decodeImage(posePhoto);
    final lines = await capturePrints(() => findPosesInVideo(frames(person)));
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(
        line,
        matches(RegExp('^${i * 33} ms: nose at 0\\.\\d+, 0\\.\\d+\$')),
      );
    }
  });
}
