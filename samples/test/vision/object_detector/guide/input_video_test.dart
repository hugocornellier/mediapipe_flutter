import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/input_video.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('a decoded video frame shows the dog', () async {
    final dog = await decodeImage(dogPhoto);
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(
        model: VisionModels.objectDetector,
        runningMode: RunningMode.video,
        maxResults: 5,
      ),
    );
    try {
      final result = await detector.detectForVideo(
        videoFrame(dog.rgba, dog.width, dog.height),
        timestampMilliseconds: 0,
      );
      expectDog(result);
    } finally {
      await detector.dispose();
    }
  });
}
