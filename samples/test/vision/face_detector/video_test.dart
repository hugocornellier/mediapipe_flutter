import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_detector/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the face in every video frame', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(() => findFacesInVideo(frames(portrait)));
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(line, startsWith('${i * 33} ms: face at '));
      expect(numberAfter(line, 'confidence'), greaterThanOrEqualTo(0.7));
    }
  });
}
