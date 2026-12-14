import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_detector/rgb_pixels.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the face in RGB pixels', () async {
    final rgb = readRgb(
      '$visionFixtures/face_detection/portrait-301x209.rgb',
      301,
      209,
    );
    final lines = await capturePrints(() => findFacesInRgb(rgb, 301, 209));
    expect(lines, [matches(RegExp(r'^Face at \d+,\d+, \d+x\d+$'))]);
  });
}
