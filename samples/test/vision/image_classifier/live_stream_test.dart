import 'package:flutter_test/flutter_test.dart';

import '../../../vision/image_classifier/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('names the dog in live frames', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => classifyFramesLive(frames(dog)));
    final results = lines.where((l) => l.contains(' ms: ')).toList();
    expect(results, isNotEmpty);
    for (final line in results) {
      expect(line, matches(RegExp(r'^\d+ ms: golden retriever 0\.\d\d, ')));
      expect(line.split(', '), hasLength(3));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(results.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
