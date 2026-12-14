import 'package:flutter_test/flutter_test.dart';

import '../../../vision/hand_landmarker/input_video.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the hand in every video frame', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(
      () => analyzeVideo(
        frames(hand).map(
          (f) => (
            rgba: f.rgba,
            width: f.width,
            height: f.height,
            timestampMs: f.milliseconds,
            rotationDegrees: 0,
          ),
        ),
      ),
    );
    expect(lines, ['0 ms: 1 hands', '33 ms: 1 hands', '66 ms: 1 hands']);
  });
}
