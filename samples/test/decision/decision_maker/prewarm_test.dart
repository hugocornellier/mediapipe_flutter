import 'package:flutter_test/flutter_test.dart';

import '../../../decision/decision_maker/prewarm.dart';
import '../../harness.dart';
import '_messages.dart';

void main() {
  setUpSamples();

  test('routes each message to its team', () async {
    final lines = await capturePrints(() => route(messages));
    expect(lines, [
      '"${messages[0]}" topic: shipping',
      '"${messages[1]}" topic: billing',
      '"${messages[2]}" topic: other',
    ]);
  });
}
