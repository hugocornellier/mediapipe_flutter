import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the face in camera frames', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(
      () => countFacesLive(
        frames(
          portrait,
        ).map((f) => (rgba: f.rgba, width: f.width, height: f.height)),
      ),
    );
    expect(lines, isNotEmpty);
    for (final line in lines) {
      expect(line, matches(RegExp(r'^\d+: 1$')));
    }
  });
}
