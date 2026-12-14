import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_embedder/question_answering.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('scores the answer above the other documents', () async {
    final lines = await capturePrints(
      () => bestAnswer('How tall is Mount Everest?', {
        'Everest': 'Mount Everest is 8,849 metres above sea level.',
        'Bread': 'Knead the dough for ten minutes, then let it rise.',
        'Football': 'The final ended two goals to one after extra time.',
      }),
    );
    expect(lines, [
      startsWith('Everest: '),
      startsWith('Bread: '),
      startsWith('Football: '),
    ]);
    final scores = [for (final line in lines) numberAfter(line, ': ')];
    expect(scores[0], greaterThan(scores[1]));
    expect(scores[0], greaterThan(scores[2]));
  });
}
