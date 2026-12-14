import 'package:flutter_test/flutter_test.dart';

import '../../../vision/hand_landmarker/input_live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the hand in camera frames', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final lines = await capturePrints(
      () => analyzeCameraStream(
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
    expect(lines, isNotEmpty);
    for (final line in lines) {
      expect(line, matches(RegExp(r'^(0|33|66) ms: 1 hands$')));
    }
  });
}
