import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/create_live_stream.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('creates a live detector that hands results to onResult', () async {
    final results = <ObjectDetectorResult>[];
    final first = Completer<void>();
    final detector = await createLiveDetector((result) {
      results.add(result);
      if (!first.isCompleted) first.complete();
    });
    try {
      final dog = await decodeImage(dogPhoto);
      detector.detectAsync(
        VisionImage.fromPixels(
          pixels: dog.rgba,
          width: dog.width,
          height: dog.height,
          format: VisionPixelFormat.rgba,
        ),
        timestampMilliseconds: 0,
      );
      await first.future.timeout(const Duration(minutes: 1));
    } finally {
      await detector.dispose();
    }
    expect(results, hasLength(1));
    expect(results.single.timestampMilliseconds, 0);
    expectDog(results.single);
  });
}
