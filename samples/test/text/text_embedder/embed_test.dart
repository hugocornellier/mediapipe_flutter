import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_embedder/embed.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('rates paraphrases above unrelated sentences', () async {
    final close = await compareSentences(
      "It's a sunny day today.",
      'The weather is bright and clear.',
    );
    final far = await compareSentences(
      "It's a sunny day today.",
      'Add the flour to the eggs and stir.',
    );
    expect(await compareSentences('A cat.', 'A cat.'), closeTo(1, 1e-4));
    expect(close, greaterThan(far));
    expect(close, inInclusiveRange(0, 1));
  });
}
