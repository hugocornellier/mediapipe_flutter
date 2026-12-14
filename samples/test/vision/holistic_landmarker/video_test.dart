import 'package:flutter_test/flutter_test.dart';

import '../../../vision/holistic_landmarker/video.dart';
import '../../harness.dart';

final _person = RegExp(
  r'^(0|33|66) ms: 478 face, 33 pose, 0 left hand and 0 right hand landmarks$',
);

void main() {
  setUpSamples();

  test('tracks the person in every video frame', () async {
    final person = await decodeImage(facePhoto);
    final lines = await capturePrints(() => trackPersonInVideo(frames(person)));
    expect(lines, [matches(_person), matches(_person), matches(_person)]);
  });
}
