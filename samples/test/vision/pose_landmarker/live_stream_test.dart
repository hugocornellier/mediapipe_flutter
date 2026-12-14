import 'package:flutter_test/flutter_test.dart';

import '../../../vision/pose_landmarker/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("finds the person's nose in live frames", () async {
    final person = await decodeImage(posePhoto);
    final lines = await capturePrints(() => findPosesLive(frames(person)));
    final noses = lines.where((l) => l.contains(' ms: ')).toList();
    expect(noses, isNotEmpty);
    for (final line in noses) {
      expect(line, matches(RegExp(r'^\d+ ms: nose at 0\.\d+, 0\.\d+$')));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(noses.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
