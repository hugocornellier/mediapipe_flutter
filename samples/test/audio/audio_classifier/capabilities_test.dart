import 'package:flutter_test/flutter_test.dart';

import '../../../audio/audio_classifier/capabilities.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('audio classification runs on the CPU here', () async {
    expect(await audioAvailable(), isTrue);
  });
}
