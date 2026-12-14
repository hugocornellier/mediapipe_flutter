import 'package:flutter_test/flutter_test.dart';

import '../../../decision/decision_maker/batch.dart';
import '../../harness.dart';
import '_messages.dart';

final _line = RegExp(
  r'^"(.+)" refund: (true|false), topic: (shipping|billing|other), '
  r'mood: (very unhappy|unhappy|neutral|happy)$',
);

void main() {
  setUpSamples();

  test('triages each message', () async {
    final lines = await capturePrints(() => triage(messages));
    expect(lines, hasLength(messages.length));
    final parts = [for (final line in lines) _line.firstMatch(line)];
    expect(parts, everyElement(isNotNull), reason: lines.join('\n'));
    expect([for (final p in parts) p!.group(1)], messages);
    expect(parts[0]!.group(3), 'shipping');
    expect(parts[1]!.group(3), 'billing');
    expect(parts[1]!.group(2), 'true');
    expect(parts[2]!.group(2), 'false');
    expect(parts[2]!.group(4), 'happy');
  });
}
