import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../core/model_store/clear.dart';
import '../../harness.dart';

void main() {
  // A support folder of its own: clearing it must not touch the copies the
  // other test files share.
  final support = Directory.systemTemp.createTempSync('sample_clear_');
  setUpSamples(support: support);
  tearDownAll(() => support.deleteSync(recursive: true));

  test(
    'clears the store, and a bundled model comes back from the app',
    () async {
      // A model an earlier version of the app downloaded.
      final old =
          File('${support.path}/mediapipe/models/0123456789abcdef/old.tflite')
            ..createSync(recursive: true)
            ..writeAsStringSync('old model');
      final lines = await capturePrints(removeDownloadedModels);
      expect(old.existsSync(), isFalse);
      // This app bundles yamnet, so the store copies it out of the app again.
      expect(lines, ['Before: ready', 'After: ready']);
    },
  );
}
