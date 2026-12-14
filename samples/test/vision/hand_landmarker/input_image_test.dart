import 'package:flutter_test/flutter_test.dart';

import '../../../vision/hand_landmarker/input_image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('a file and its pixels give the same hand', () async {
    final hand = await decodeImage(thumbUpPhoto);
    final results = await detectImages(
      thumbUpPhoto,
      hand.rgba,
      hand.width,
      hand.height,
    );
    expect(results, hasLength(2));
    final [fromFile, fromPixels] = results;
    expect(fromFile.handLandmarks, hasLength(1));
    expect(fromPixels.handLandmarks, hasLength(1));
    expect(fromFile.handLandmarks.single, hasLength(21));
    final a = fromFile.handLandmarks.single.first;
    final b = fromPixels.handLandmarks.single.first;
    // Two decoders of one JPEG differ by a few levels, not a hand's width.
    expect(a.x, closeTo(b.x, 0.03));
    expect(a.y, closeTo(b.y, 0.03));
  });
}
