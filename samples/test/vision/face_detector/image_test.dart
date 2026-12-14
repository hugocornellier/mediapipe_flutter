import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/face_detector/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the one face in a portrait', () async {
    final lines = await capturePrints(
      () => findFaces(VisionImage.fromFile(facePhoto)),
    );
    final face = lines.singleWhere((l) => l.startsWith('Face at '));
    // Google's detector puts the face 401,212 from the corner, 461 px wide.
    expect(numberAfter(face, ', '), closeTo(461, 30));
    final confidence = lines.singleWhere((l) => l.startsWith('Confidence '));
    expect(numberAfter(confidence, 'Confidence'), greaterThanOrEqualTo(0.7));
  });
}
