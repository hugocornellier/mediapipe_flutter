import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_classifier/region_of_interest.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('classifies each half of a picture on its own', () async {
    final lines = await capturePrints(
      () => classifyHalves(
        VisionImage.fromFile(
          '$visionFixtures/interactive_segmentation/cats_and_dogs.jpg',
        ),
      ),
    );
    // A cat and a poodle on the left, a corgi and a cat on the right.
    expect(lines, [
      matches(RegExp(r'^Left half: .+ \(0\.\d\d\)$')),
      matches(RegExp(r'^Right half: .+ \(0\.\d\d\)$')),
    ]);
    // ImageNet's "Pembroke, Pembroke Welsh corgi".
    expect(lines.last, startsWith('Right half: Pembroke ('));
    expect(lines.first, isNot(contains('Pembroke')));
  });
}
