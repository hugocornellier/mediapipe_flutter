import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/image_classifier/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('names a golden retriever, best first', () async {
    final lines = await capturePrints(
      () => classifyPhoto(VisionImage.fromFile(dogPhoto)),
    );
    expect(lines, hasLength(3));
    expect(lines.first, startsWith('golden retriever: '));
    final scores = [for (final line in lines) numberAfter(line, ': ')];
    expect(scores, orderedEquals([...scores]..sort((a, b) => b.compareTo(a))));
    expect(scores.first, greaterThan(0.3));
  });
}
