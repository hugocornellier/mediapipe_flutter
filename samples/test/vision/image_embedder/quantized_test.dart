import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_embedder/quantized.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('compares quantized embeddings', () async {
    final same = await capturePrints(
      () => compareCompact(
        VisionImage.fromFile(dogPhoto),
        VisionImage.fromFile(dogPhoto),
      ),
    );
    final different = await capturePrints(
      () => compareCompact(
        VisionImage.fromFile(dogPhoto),
        VisionImage.fromFile(facePhoto),
      ),
    );
    // MobileNetV3-Small's 1024 values, one byte each.
    expect(same, ['1024 bytes each', 'Similarity: 1.00']);
    expect(different.first, '1024 bytes each');
    expect(numberAfter(different.last, 'Similarity:'), lessThan(0.9));
  });
}
