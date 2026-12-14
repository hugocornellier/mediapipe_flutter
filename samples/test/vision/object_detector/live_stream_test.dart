import 'package:flutter_test/flutter_test.dart';

import '../../../vision/object_detector/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the dog in live frames', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => detectObjectsLive(frames(dog)));
    expect(lines, contains(matches(RegExp(r'^\d+ ms: dog at \d+,\d+$'))));
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
  });
}
