import 'package:flutter_test/flutter_test.dart';

import '../../../audio/text_to_speech/utterance.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("lists the voices and speaks in the locale's first one", () async {
    final lines = await capturePrints(() async {
      final speech = await speakInLocale('Good morning, how are you?', 'en-US');
      expect(speech, isNotNull);
      expect(speech!.length, greaterThan(12000));
      expect(speech.any((v) => v.abs() > 0.05), isTrue);
    });
    final voice = RegExp(r'^(\w+) \((.+)\): (.+)$');
    final voices = lines.takeWhile((l) => voice.hasMatch(l)).toList();
    expect(voices, isNotEmpty);
    final firstEnUs = voices.firstWhere((l) => l.endsWith(': en-US'));
    expect(
      lines[voices.length],
      'Speaking in ${voice.firstMatch(firstEnUs)!.group(1)}',
    );
  });

  test('falls back to the default voice for a locale none speaks', () async {
    final lines = await capturePrints(() async {
      expect(await speakInLocale('Hello.', 'xx-XX'), isNotNull);
    });
    expect(lines.last, 'Speaking in the default voice');
  });
}
