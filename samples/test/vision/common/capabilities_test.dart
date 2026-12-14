import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../vision/common/capabilities.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('reports the CPU for every vision task', () async {
    final lines = await capturePrints(reportVisionSupport);
    final tasks = {
      for (final line in lines.where((l) => !l.startsWith(' ')))
        line.substring(0, line.indexOf(': ')): line.substring(
          line.indexOf(': ') + 2,
        ),
    };
    expect(tasks, hasLength(11));
    for (final MapEntry(key: task, value: delegates) in tasks.entries) {
      // Windows has no Interactive Segmenter runtime.
      if (Platform.isWindows && task == 'Interactive Segmenter') continue;
      expect(delegates.split(', '), contains('cpu'), reason: task);
    }
  });
}
