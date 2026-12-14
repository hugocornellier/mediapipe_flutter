import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_audio/mediapipe_audio.dart';

import '../../../audio/audio_transcriber/prewarm.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('transcribes each clip after warming up', () async {
    final speech = wavSamples(speechClip);
    final lines = await capturePrints(
      () => transcribeAll([
        AudioData(samples: speech, sampleRate: 16000),
        // The same clip with a second of silence in front.
        AudioData(
          samples: Float32List(16000 + speech.length)..setAll(16000, speech),
          sampleRate: 16000,
        ),
      ]),
    );
    expect(lines, hasLength(2));
    for (final line in lines) {
      expect(words(line), words(speechText));
    }
  });
}
