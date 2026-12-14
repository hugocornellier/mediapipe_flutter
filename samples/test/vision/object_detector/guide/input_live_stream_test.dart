import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../../vision/object_detector/guide/input_live_stream.dart';
import '../../../harness.dart';
import '_dog.dart';

void main() {
  setUpSamples();

  test('a padded BGRA camera frame shows the dog', () async {
    final dog = await decodeImage(dogPhoto);
    // As an Apple camera delivers it: BGRA, each row padded to 64 bytes more.
    final bytesPerRow = dog.width * 4 + 64;
    final bgra = Uint8List(bytesPerRow * dog.height);
    for (var y = 0; y < dog.height; y++) {
      for (var x = 0; x < dog.width; x++) {
        final from = (y * dog.width + x) * 4;
        final to = y * bytesPerRow + x * 4;
        bgra[to] = dog.rgba[from + 2];
        bgra[to + 1] = dog.rgba[from + 1];
        bgra[to + 2] = dog.rgba[from];
        bgra[to + 3] = 255;
      }
    }
    final detector = await ObjectDetector.create(
      ObjectDetectorOptions(
        model: VisionModels.objectDetector,
        runningMode: RunningMode.liveStream,
        maxResults: 5,
      ),
    );
    final result = detector.results.first;
    try {
      detector.detectAsync(
        cameraFrame(
          bgra,
          width: dog.width,
          height: dog.height,
          bytesPerRow: bytesPerRow,
        ),
        timestampMilliseconds: 0,
      );
      expectDog(await result.timeout(const Duration(minutes: 1)));
    } finally {
      await detector.dispose();
    }
  });
}
