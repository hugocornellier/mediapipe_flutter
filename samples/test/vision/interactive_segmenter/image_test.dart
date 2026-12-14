import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/interactive_segmenter/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test(
    'selects the dog under a stroke at the center',
    () async {
      final mask = await selectObject(VisionImage.fromFile(dogPhoto));
      expect((mask.width, mask.height), (640, 640));
      double at(double x, double y) =>
          mask.confidence[(y * mask.height).floor() * mask.width +
              (x * mask.width).floor()];
      // The stroke's object, not the grass in the corners.
      expect(at(0.5, 0.5), greaterThan(0.5));
      expect(at(0.02, 0.02), lessThan(0.5));
      expect(at(0.98, 0.02), lessThan(0.5));
      final share =
          mask.confidence.where((c) => c > 0.5).length / mask.confidence.length;
      expect(share, inInclusiveRange(0.2, 0.9));
    },
    // Google ships no Interactive Segmenter runtime for Windows.
    skip: Platform.isWindows ? 'No Interactive Segmenter on Windows' : false,
  );
}
