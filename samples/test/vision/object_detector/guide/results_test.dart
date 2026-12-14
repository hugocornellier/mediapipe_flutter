import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/results.dart';
import '../../../harness.dart';

void main() {
  setUpSamples();

  test("prints each detection's box and categories", () async {
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(model: VisionModels.objectDetector, maxResults: 5),
    );
    final ObjectDetectorResult result;
    try {
      result = await detector.detect(VisionImage.fromFile(dogPhoto));
    } finally {
      await detector.dispose();
    }
    final lines = await capturePrints(() async => printDetections(result));
    expect(lines.first, 'Detection #0:');
    expect(
      lines[1],
      matches(
        RegExp(r'^  Box: \(left: \d+, top: \d+, right: \d+, bottom: \d+\)$'),
      ),
    );
    expect(
      lines,
      contains(matches(RegExp(r'^  Category: dog \(score 0\.\d\d\)$'))),
    );
    expect(
      lines.where((l) => l.startsWith('Detection #')),
      hasLength(result.detections.length),
    );
  });
}
