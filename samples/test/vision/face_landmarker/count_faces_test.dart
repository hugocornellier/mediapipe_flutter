import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/count_faces.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('counts the one face in a portrait', () async {
    final portrait = await decodeImage(facePhoto);
    expect(await countFaces(portrait.rgba, portrait.width, portrait.height), 1);
  });

  test('counts no face in a blank frame', () async {
    final blank = Uint8List(64 * 64 * 4)..fillRange(0, 64 * 64 * 4, 128);
    expect(await countFaces(blank, 64, 64), 0);
  });
}
