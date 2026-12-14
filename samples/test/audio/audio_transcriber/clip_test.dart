import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../audio/audio_transcriber/clip.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('transcribes the clip as Google does', () async {
    final text = await transcribeClip(File(speechClip).readAsBytesSync());
    expect(words(text), words(speechText));
  });
}
