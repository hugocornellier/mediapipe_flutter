import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/face_landmarker/expressions_image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('prints the three strongest blendshapes, strongest first', () async {
    final lines = await capturePrints(
      () => readExpression(VisionImage.fromFile(facePhoto)),
    );
    expect(lines, hasLength(3));
    final scores = [for (final line in lines) numberAfter(line, ': ')];
    for (final line in lines) {
      expect(line, matches(RegExp(r'^[a-zA-Z_]+: [01]\.\d\d$')));
    }
    expect(scores, orderedEquals([...scores]..sort((a, b) => b.compareTo(a))));
    expect(scores.first, greaterThan(0.1));
  });
}
