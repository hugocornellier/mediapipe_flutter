import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../audio/audio_classifier/clip.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("hears speech in each of the clip's windows", () async {
    final lines = await capturePrints(
      () => classifyClip(File(speechClip).readAsBytesSync()),
    );
    // Google's Python AudioClassifier on the same clip, in
    // official_reference.json: Speech in the first four 975 ms windows, then
    // the silence after.
    expect(lines.take(4), [
      '0 ms: Speech',
      '975 ms: Speech',
      '1950 ms: Speech',
      '2925 ms: Speech',
    ]);
    expect(lines, hasLength(5));
    expect(lines.last, startsWith('3900 ms: '));
  });
}
