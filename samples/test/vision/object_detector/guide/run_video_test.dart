import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/run_video.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('detects the dog in a video frame at its presentation time', () async {
    final dog = await decodeImage(dogPhoto);
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(
        model: VisionModels.objectDetector,
        runningMode: RunningMode.video,
        maxResults: 5,
      ),
    );
    try {
      final result = await detectVideoFrame(
        detector,
        VisionImage.fromPixels(
          pixels: dog.rgba,
          width: dog.width,
          height: dog.height,
          format: VisionPixelFormat.rgba,
        ),
        const Duration(milliseconds: 33),
      );
      expect(result.timestampMilliseconds, 33);
      expectDog(result);
    } finally {
      await detector.dispose();
    }
  });
}
