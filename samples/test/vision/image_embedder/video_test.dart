import 'package:flutter_test/flutter_test.dart';

import '../../../vision/image_embedder/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('compares each video frame with the one before', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => compareFramesInVideo(frames(dog)));
    // The first frame has none before it; the same picture is alike.
    expect(lines, [
      '33 ms: 1.000 like the frame before',
      '66 ms: 1.000 like the frame before',
    ]);
  });
}
