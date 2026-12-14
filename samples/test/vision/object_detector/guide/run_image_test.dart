import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/run_image.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('detects the dog in an image', () async {
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(model: VisionModels.objectDetector, maxResults: 5),
    );
    try {
      expectDog(await detectImage(detector, VisionImage.fromFile(dogPhoto)));
    } finally {
      await detector.dispose();
    }
  });
}
