import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

/// The categories [result] names, best first.
List<String> names(ObjectDetectorResult result) => [
  for (final detection in result.detections)
    detection.categories.first.categoryName ?? '',
];

/// Expects [result] to hold the dog of the gallery's dog photo.
void expectDog(ObjectDetectorResult result) {
  expect(names(result), contains('dog'));
  expect(result.detections.length, inInclusiveRange(1, 5));
}
