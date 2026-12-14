import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../retrieval/semantic_retriever/image.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the same photo at another size first', () async {
    final lines = await capturePrints(
      () async => similarPhotos({
        'cat': File(catPhoto).readAsBytesSync(),
        'dog': File(dogPhoto).readAsBytesSync(),
        'elephant': File('$gallery/elephant.png').readAsBytesSync(),
      }, await resizedPng(dogPhoto, 320)),
    );
    expect(lines, hasLength(3));
    expect(lines.first, startsWith('dog: '));
    final scores = [for (final line in lines) numberAfter(line, ': ')];
    expect(scores, orderedEquals([...scores]..sort((a, b) => b.compareTo(a))));
    expect(scores.first, greaterThan(0.9));
  });
}
