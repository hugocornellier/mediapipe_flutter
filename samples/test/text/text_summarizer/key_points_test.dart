import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_summarizer/key_points.dart';
import '../../harness.dart';
import '_article.dart';

void main() {
  setUpSamples();

  test('lists the key points of a story', () async {
    final lines = await capturePrints(() => listKeyPoints(article));
    expect(lines, isNotEmpty);
    expect(lines.length, lessThanOrEqualTo(10));
    for (final line in lines) {
      expect(line.trim(), isNotEmpty);
      expect(line, isNot(startsWith('* ')));
    }
    expect(lines.join(' ').toLowerCase(), contains('library'));
  });
}
