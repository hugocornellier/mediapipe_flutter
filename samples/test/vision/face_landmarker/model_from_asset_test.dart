import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../vision/face_landmarker/model_from_asset.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('creates the task from an app asset', () async {
    // The app the sample is for declares assets/models/face_landmarker.task;
    // this serves Google's bundle under that key.
    final model = File(
      'assets/mediapipe/${VisionModels.faceLandmarker.sha256}',
    ).readAsBytesSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final key = utf8.decode(message!.buffer.asUint8List());
          if (key != 'assets/models/face_landmarker.task') return null;
          return ByteData.sublistView(model);
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', null),
    );
    final landmarker = await createFromAsset();
    try {
      final result = await landmarker.detect(VisionImage.fromFile(facePhoto));
      expect(result.faceLandmarks, hasLength(1));
      expect(result.faceLandmarks.single, hasLength(478));
    } finally {
      await landmarker.dispose();
    }
  });
}
