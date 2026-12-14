import 'package:flutter_test/flutter_test.dart';

import '../../../vision/object_detector/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the dog in every video frame', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => detectObjectsInVideo(frames(dog)));
    for (final ms in [0, 33, 66]) {
      expect(lines, contains(matches(RegExp('^$ms ms: dog at \\d+,\\d+\$'))));
    }
  });
}
