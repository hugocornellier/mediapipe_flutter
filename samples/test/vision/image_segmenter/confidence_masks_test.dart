import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_segmenter/confidence_masks.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("measures each category's share of the picture", () async {
    final lines = await capturePrints(
      () => measureCategories(VisionImage.fromFile(dogPhoto)),
    );
    // DeepLab v3's Pascal VOC categories that cover any pixel.
    for (final line in lines) {
      expect(line, matches(RegExp(r'^[a-z ]+: \d+\.\d% of the image$')));
    }
    final shares = {
      for (final line in lines)
        line.substring(0, line.indexOf(': ')): numberAfter(line, ': '),
    };
    expect(shares['dog'], greaterThan(20));
    expect(shares['background'], greaterThan(10));
    expect(shares.keys, isNot(contains('person')));
  });
}
