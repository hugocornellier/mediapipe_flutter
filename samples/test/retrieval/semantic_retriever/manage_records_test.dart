import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/semantic_retriever/manage_records.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('filters, deletes and lists the records', () async {
    final lines = await capturePrints(todoList);
    // Shopping notes only, then what is left after each delete.
    final hits = lines.take(lines.length - 2).toList();
    for (final hit in hits) {
      expect(hit, matches(RegExp(r'^(milk|eggs): (0\.[6-9]\d|1\.00)$')));
    }
    expect(lines.sublist(lines.length - 2), ['[dentist]', '[]']);
  });
}
