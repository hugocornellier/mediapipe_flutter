import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_segmenter/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('labels the center pixel of a dog photo', () async {
    final lines = await capturePrints(
      () => segmentScene(VisionImage.fromFile(dogPhoto)),
    );
    expect(lines, ['The center pixel is dog']);
  });
}
