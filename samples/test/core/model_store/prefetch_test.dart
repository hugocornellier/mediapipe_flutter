import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../core/model_store/prefetch.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test("prints the path of the model's file on this device", () async {
    final lines = await capturePrints(prepareModels);
    expect(lines, hasLength(1));
    final file = File(lines.single);
    expect(file.isAbsolute, isTrue);
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(1000000));
  });
}
