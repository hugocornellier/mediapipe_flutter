import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_summarizer/capabilities.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('the CPU can summarize on this host', () async {
    expect(await canSummarize(), isTrue);
  });
}
