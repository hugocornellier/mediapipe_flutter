import 'package:flutter_test/flutter_test.dart';

import '../../../vision/image_embedder/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('compares each live frame with the one before', () async {
    final dog = await decodeImage(dogPhoto);
    final lines = await capturePrints(() => compareFramesLive(frames(dog)));
    final results = lines.where((l) => l.contains(' ms: ')).toList();
    // The first frame has none before it.
    for (final line in results) {
      expect(line, matches(RegExp(r'^\d+ ms: 1\.000 like the frame before$')));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
  });
}
