import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/universal_embedder/audio.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('matches speech to its description better than to birdsong', () async {
    final speech = wavSamples(speechClip);
    final talking = await soundMatch(speech, 'A person speaking.');
    final birds = await soundMatch(speech, 'Birds singing in a forest.');
    expect(talking, greaterThan(birds));
    expect(talking, inInclusiveRange(-1, 1));
  });
}
