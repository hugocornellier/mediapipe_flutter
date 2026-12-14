import 'package:flutter_test/flutter_test.dart';

import '../../../text/language_detector/detect.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('detects French, most likely first', () async {
    final lines = await capturePrints(
      () => detectLanguage('Bonjour tout le monde, comment allez-vous ?'),
    );
    expect(lines, isNotEmpty);
    expect(lines.length, lessThanOrEqualTo(3));
    expect(lines.first, startsWith('fr: '));
    expect(numberAfter(lines.first, 'fr:'), greaterThan(0.5));
  });

  test('detects Japanese', () async {
    final lines = await capturePrints(() => detectLanguage('今日はいい天気ですね。'));
    expect(lines.first, startsWith('ja: '));
  });
}
