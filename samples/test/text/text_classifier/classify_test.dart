import 'package:flutter_test/flutter_test.dart';

import '../../../text/text_classifier/classify.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("prints the sentiment of 'Hello, world!'", () async {
    final lines = await capturePrints(classify);
    expect(lines, [matches(RegExp(r'^(positive|negative): [0-9.]+$'))]);
    // The top of two categories.
    expect(numberAfter(lines.single, ': '), greaterThanOrEqualTo(0.5));
  });
}
