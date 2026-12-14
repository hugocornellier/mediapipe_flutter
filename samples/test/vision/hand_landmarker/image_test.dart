import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/hand_landmarker/image.dart';
import '../../harness.dart';

final _hand = RegExp(r'^(Left|Right) hand, wrist at ([0-9.]+), ([0-9.]+)$');

void main() {
  setUpSamples();

  test('finds the hand and its wrist', () async {
    final lines = await capturePrints(
      () => findHands(VisionImage.fromFile(thumbUpPhoto)),
    );
    expect(lines, [matches(_hand)]);
    final match = _hand.firstMatch(lines.single)!;
    expect(match.group(1), 'Right');
    // The wrist is in the picture's lower half.
    expect(double.parse(match.group(2)!), inInclusiveRange(0, 1));
    expect(double.parse(match.group(3)!), inInclusiveRange(0.5, 1));
  });

  test('finds no hand in a photo of a dog', () async {
    final lines = await capturePrints(
      () => findHands(VisionImage.fromFile(dogPhoto)),
    );
    expect(lines, isEmpty);
  });
}
