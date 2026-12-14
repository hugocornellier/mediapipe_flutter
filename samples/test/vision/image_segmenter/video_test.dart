import 'package:flutter_test/flutter_test.dart';

import '../../../vision/image_segmenter/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('labels the center pixel of every video frame', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => segmentSceneInVideo(frames(dog)));
    expect(lines, [
      '0 ms: the center pixel is dog',
      '33 ms: the center pixel is dog',
      '66 ms: the center pixel is dog',
    ]);
  });
}
