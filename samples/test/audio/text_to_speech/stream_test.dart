import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../../audio/text_to_speech/stream.dart';
import '../../harness.dart';

const _text = 'Hello there. This is the second sentence, and it is longer.';

void main() {
  setUpSamples();

  test('plays each chunk as it is ready and times every word', () async {
    final played = <Float32List>[];
    final rates = <int>{};
    final lines = await capturePrints(
      () => speakAsReady(
        _text,
        play: (samples, rate) {
          played.add(samples);
          rates.add(rate);
        },
      ),
    );
    expect(played.length, greaterThan(1));
    expect(rates, hasLength(1));
    final seconds = played.fold<int>(0, (n, s) => n + s.length) / rates.single;
    expect(seconds, inInclusiveRange(1.5, 15));
    expect(played.any((s) => s.any((v) => v.abs() > 0.05)), isTrue);
    final spoken = RegExp(r'^chunk \d+: (.+) at (\d+\.\d\d) s$');
    for (final line in lines) {
      expect(line, matches(spoken));
    }
    expect(
      [for (final line in lines) spoken.firstMatch(line)!.group(1)].join(' '),
      _text,
    );
    final times = [
      for (final line in lines)
        double.parse(spoken.firstMatch(line)!.group(2)!),
    ];
    expect(times, orderedEquals([...times]..sort()));
  });

  test('stops when asked', () async {
    final played = <Float32List>[];
    await speakAsReady(
      _text * 4,
      play: (samples, _) => played.add(samples),
      stop: Future<void>.value(),
    );
    expect(played.length, lessThan(4));
  });
}
