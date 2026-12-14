import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/semantic_retriever/persistent_database.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('keeps the notes of earlier runs', () async {
    final folder = Directory.systemTemp.createTempSync('sample_notes_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final database = '${folder.path}/notes.db';
    final lines = await capturePrints(() async {
      await keepNote(database, 'milk', 'Buy milk and bread.');
      await keepNote(database, 'dentist', 'See the dentist on Tuesday.');
    });
    expect(lines, hasLength(2));
    expect(lines.first, '[milk]');
    expect(lines.last.replaceAll(RegExp(r'[\[\] ]'), '').split(',')..sort(), [
      'dentist',
      'milk',
    ]);
    expect(File(database).existsSync(), isTrue);
  });
}
