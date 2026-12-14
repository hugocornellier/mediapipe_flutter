import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('prints the 478 landmarks of the face', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(
      () => detectFaces(portrait.rgba, portrait.width, portrait.height),
    );
    expect(lines, hasLength(2));
    expect(lines.first, '478 landmarks');
    // Normalized coordinates, inside the face's box.
    final first = RegExp(
      r'^First landmark: ([0-9.]+), ([0-9.]+)$',
    ).firstMatch(lines.last)!;
    expect(double.parse(first.group(1)!), inInclusiveRange(0.3, 0.7));
    expect(double.parse(first.group(2)!), inInclusiveRange(0.2, 0.9));
  });
}
