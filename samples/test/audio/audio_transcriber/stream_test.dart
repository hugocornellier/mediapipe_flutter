import 'package:flutter_test/flutter_test.dart';

import '../../../audio/audio_transcriber/stream.dart';
import '../../harness.dart';

final _segment = RegExp(r'^(\d+)-(\d+) ms (final|interim): (.*)$');

void main() {
  setUpSamples();

  test('transcribes the microphone blocks as it hears them', () async {
    final lines = await capturePrints(
      () => transcribeLive(blocks(wavSamples(speechClip))),
    );
    expect(lines, isNotEmpty);
    for (final line in lines) {
      expect(line, matches(_segment));
    }
    final finals = [
      for (final line in lines)
        if (_segment.firstMatch(line)!.group(3) == 'final')
          _segment.firstMatch(line)!.group(4)!,
    ];
    expect(words(finals.join(' ')), words(speechText));
  });
}
