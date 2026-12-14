import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/create_image.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('creates an image-mode detector that finds the dog', () async {
    final detector = await createImageDetector();
    try {
      expectDog(await detector.detect(VisionImage.fromFile(dogPhoto)));
    } finally {
      await detector.dispose();
    }
  });
}
