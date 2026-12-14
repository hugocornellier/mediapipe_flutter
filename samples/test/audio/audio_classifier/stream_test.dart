import 'package:flutter_test/flutter_test.dart';

import '../../../audio/audio_classifier/stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('hears speech in the microphone blocks', () async {
    final lines = await capturePrints(
      () => listen(blocks(wavSamples(speechClip))),
    );
    expect(lines, isNotEmpty);
    for (final line in lines) {
      expect(line, matches(RegExp(r'^\d+ ms: .+$')));
    }
    expect(lines.where((l) => l.endsWith(': Speech')).length, greaterThan(2));
    final times = [for (final line in lines) int.parse(line.split(' ').first)];
    expect(times, orderedEquals([...times]..sort()));
  });
}
