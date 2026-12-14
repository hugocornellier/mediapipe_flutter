import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_proofreader/proofread.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('corrects grammar and spelling, at once and streamed', () async {
    final lines = await capturePrints(proofread);
    expect(lines.first, 'She goes home.');
    // The edits, in order, rebuild the corrected sentence.
    final edits = lines.skip(1).takeWhile((l) => l != 'I').toList();
    expect(edits, isNotEmpty);
    for (final edit in edits) {
      expect(
        edit,
        matches(RegExp(r'^(same|insertion|deletion|replacement): ')),
      );
    }
    expect(
      edits
          .where((e) => !e.startsWith('deletion: '))
          .map((e) => e.substring(e.indexOf(': ') + 2))
          .join(),
      'She goes home.',
    );
    // Then the stream: chunks that spell the corrected sentence, and the
    // corrections once done.
    final streamed = lines.skip(1 + edits.length).toList();
    expect(streamed.last, startsWith('[ProofreadingCorrection('));
    expect(
      streamed.take(streamed.length - 1).join(),
      'I received your message.',
    );
  });
}
