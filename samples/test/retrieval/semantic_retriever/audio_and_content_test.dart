import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/semantic_retriever/audio_and_content.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the photo by text and the memo by voice', () async {
    final speech = wavSamples(speechClip);
    final lines = await capturePrints(
      () async => searchMedia(
        // YAMNet hears an animal and a bird in it (official_reference.json).
        birdsong: wavSamples('$audioFixtures/two_heads_16000_hz_mono.wav'),
        memo: speech,
        photo: File(catPhoto).readAsBytesSync(),
        // The memo's words again, after half a second of silence.
        spokenQuery: Float32List(8000 + speech.length)..setAll(8000, speech),
      ),
    );
    expect(lines, ['A sleeping kitten: cat', 'The spoken query: memo']);
  });
}
