import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/expressions_video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('prints the strongest blendshape of every video frame', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(
      () => readExpressionsInVideo(frames(portrait)),
    );
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(
        line,
        matches(RegExp('^${i * 33} ms: [a-zA-Z_]+ [01]\\.\\d\\d\$')),
      );
    }
    for (final line in lines) {
      expect(double.parse(line.split(' ').last), greaterThan(0.1));
    }
  });
}
