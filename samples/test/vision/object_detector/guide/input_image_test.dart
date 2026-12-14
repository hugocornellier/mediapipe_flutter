import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/input_image.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('a file and its decoded bytes both show the dog', () async {
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(model: VisionModels.objectDetector, maxResults: 5),
    );
    try {
      final fromFile = imageFromFile(dogPhoto);
      final fromBytes = await imageFromBytes(File(dogPhoto).readAsBytesSync());
      expect((fromBytes.width, fromBytes.height), (640, 640));
      expectDog(await detector.detect(fromFile));
      expectDog(await detector.detect(fromBytes));
    } finally {
      await detector.dispose();
    }
  });
}
