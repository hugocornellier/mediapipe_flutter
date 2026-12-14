import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_embedder/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('a photo is most like itself', () async {
    final same = await compareImages(
      VisionImage.fromFile(dogPhoto),
      VisionImage.fromFile(dogPhoto),
    );
    final different = await compareImages(
      VisionImage.fromFile(dogPhoto),
      VisionImage.fromFile(facePhoto),
    );
    expect(same, closeTo(1, 1e-4));
    expect(different, lessThan(0.9));
  });
}
