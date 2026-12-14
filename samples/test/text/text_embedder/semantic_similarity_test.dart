import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_embedder/semantic_similarity.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('rates paraphrases above unrelated sentences', () async {
    final close = await similarity(
      'The cat sleeps on the sofa.',
      'A cat is napping on the couch.',
    );
    final far = await similarity(
      'The cat sleeps on the sofa.',
      'Interest rates rose by a quarter point.',
    );
    expect(close, greaterThan(far + 0.1));
    expect(close, lessThanOrEqualTo(1.0001));
  });
}
