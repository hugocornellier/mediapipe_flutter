import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/semantic_retriever/text.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the dog story for a puppy query', () async {
    final lines = await capturePrints(search);
    expect(lines, hasLength(2));
    expect(lines.first, startsWith('dog: '));
    expect(numberAfter(lines.first, 'dog: '), inInclusiveRange(0.3, 1));
    expect(double.parse(lines.last), inInclusiveRange(0.5, 1.0001));
  });
}
