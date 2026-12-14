import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/face_landmarker/transformation_matrixes.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('prints the head pose as a 4x4 matrix', () async {
    final lines = await capturePrints(
      () => printHeadTransforms(VisionImage.fromFile(facePhoto)),
    );
    expect(lines, hasLength(4));
    final rows = [
      for (final line in lines) line.split(' ').map(double.parse).toList(),
    ];
    for (final row in rows) {
      expect(row, hasLength(4));
    }
    // A rigid transform: the last row is 0 0 0 1, and the rotation's
    // diagonal is near 1 for a face looking at the camera.
    expect(rows.last, [0, 0, 0, 1]);
    for (var i = 0; i < 3; i++) {
      expect(rows[i][i], greaterThan(0.7));
    }
  });
}
