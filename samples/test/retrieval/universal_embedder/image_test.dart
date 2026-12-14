import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/universal_embedder/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('matches a photo to its caption better than to another', () async {
    final dog = File(dogPhoto).readAsBytesSync();
    final right = await captionMatch(dog, 'A photo of a dog.');
    final wrong = await captionMatch(dog, 'A photo of an elephant.');
    expect(right, greaterThan(wrong));
    expect(right, inInclusiveRange(-1, 1));
  });
}
