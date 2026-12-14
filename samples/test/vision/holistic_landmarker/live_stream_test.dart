import 'package:flutter_test/flutter_test.dart';

import '../../../vision/holistic_landmarker/live_stream.dart';
import '../../harness.dart';

final _person = RegExp(
  r'^\d+ ms: 478 face, 33 pose, 0 left hand and 0 right hand landmarks$',
);

void main() {
  setUpSamples();

  test('tracks the person in live frames', () async {
    final person = await decodeImage(facePhoto);
    final lines = await capturePrints(() => trackPersonLive(frames(person)));
    final results = lines.where((l) => l.contains(' ms: ')).toList();
    expect(results, isNotEmpty);
    for (final line in results) {
      expect(line, matches(_person));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(results.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
