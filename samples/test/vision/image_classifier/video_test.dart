import 'package:flutter_test/flutter_test.dart';

import '../../../vision/image_classifier/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('names the dog in every video frame', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => classifyFramesInVideo(frames(dog)));
    expect(lines, hasLength(3));
    for (final (i, line) in lines.indexed) {
      expect(line, startsWith('${i * 33} ms: golden retriever '));
    }
  });
}
