import 'package:flutter_test/flutter_test.dart';

import '../../../decision/decision_maker/single.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('a broken order: a refund, shipping and an unhappy customer', () async {
    final lines = await capturePrints(decide);
    expect(lines, hasLength(1));
    final [refund, topic, score] = lines.single.split(' ');
    expect(refund, 'true');
    expect(topic, 'shipping');
    // The expected level on the scale from 0 (very unhappy) to 3 (happy).
    expect(double.parse(score), lessThan(1.5));
  });
}
