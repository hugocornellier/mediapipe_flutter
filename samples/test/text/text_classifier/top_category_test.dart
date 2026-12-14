import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_classifier/top_category.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('tells praise from complaint', () async {
    expect(
      await topCategory('What a wonderful film, I loved every minute of it.'),
      'positive',
    );
    expect(
      await topCategory('A boring, terrible film. I want my money back.'),
      'negative',
    );
  });
}
