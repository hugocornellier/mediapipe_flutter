import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the face in every video frame', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(
      () => countFacesInVideo(frames(portrait)),
    );
    expect(lines, ['0 ms: 1 faces', '33 ms: 1 faces', '66 ms: 1 faces']);
  });
}
