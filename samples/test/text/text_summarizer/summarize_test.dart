import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_summarizer/summarize.dart';
import '../../harness.dart';
import '_article.dart';

void main() {
  setUpSamples();

  test('summarizes a story, at once and streamed', () async {
    final lines = await capturePrints(() => summarize(article));
    // The whole summary, then the same request again in chunks.
    final summary = lines.first;
    final chunks = lines.skip(1).toList();
    for (final text in [summary, chunks.join()]) {
      expect(text.toLowerCase(), contains('library'));
      expect(text.length, inExclusiveRange(20, article.length));
    }
    expect(chunks.length, greaterThan(1));
  });
}
