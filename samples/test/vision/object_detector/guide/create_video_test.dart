import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/create_video.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('creates a video-mode detector that finds the dog', () async {
    final detector = await createVideoDetector();
    try {
      final dog = await decodeImage(dogPhoto);
      final result = await detector.detectForVideo(
        VisionImage.fromPixels(
          pixels: dog.rgba,
          width: dog.width,
          height: dog.height,
          format: VisionPixelFormat.rgba,
        ),
        timestampMilliseconds: 0,
      );
      expectDog(result);
    } finally {
      await detector.dispose();
    }
  });
}
