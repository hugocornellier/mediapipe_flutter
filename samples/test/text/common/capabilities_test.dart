import 'package:flutter_test/flutter_test.dart';

import '../../../text/common/capabilities.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('reports the CPU for every text task', () async {
    final lines = await capturePrints(reportTextSupport);
    final tasks = {
      for (final line in lines.where((l) => !l.startsWith(' ')))
        line.substring(0, line.indexOf(':')): line.substring(
          line.indexOf(':') + 1,
        ),
    };
    expect(tasks.keys, [
      'Text Classifier',
      'Language Detector',
      'Text Embedder',
      'EmbeddingGemma',
      'Proofreader',
      'Summarizer',
    ]);
    for (final MapEntry(key: task, value: delegates) in tasks.entries) {
      expect(delegates.trim().split(', '), contains('cpu'), reason: task);
    }
  });
}
