import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mediapipe_gallery/catalog.dart';
import 'package:mediapipe_gallery/live/task_models.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import 'support/sdk_frames.dart';

/// As in sdk_detection_tasks_test.dart: `skip` runs CPU only, where the
/// simulator aborts in Google's Metal preprocessing.
const _gpu = String.fromEnvironment('SDK_GPU', defaultValue: 'optional');

/// Every Face Detector model the gallery's menu offers downloads from
/// Google, matches its pin and finds the portrait's face on each delegate
/// the page offers.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final model in taskModels['face_detector']!) {
    testWidgets('Face Detector runs ${model.name}', (tester) async {
      await tester.runAsync(() async {
        final platform = (await queryFaceDetectorCapabilities()).platform;
        final task = supportedTasks(platform, {'face_detector'}).single;
        final delegates = [
          for (final delegate in task.capabilities(platform).supportedDelegates)
            if (delegate == Delegate.cpu || _gpu != 'skip') delegate,
        ];
        expect(delegates, contains(Delegate.cpu));
        final bytes = await downloadModel(model);
        final frame = await loadSample('portrait.jpg');
        for (final delegate in delegates) {
          // MediaPipe 1.3.0's Android and macOS (Metal) GPU delegates
          // compile the whole model or refuse it, and the sparse model has
          // ops they do not run (Pixel 8a Mali and Galaxy S24 Adreno, Test
          // Lab run 46693553868; M4 Max and the macos-15 runner, sandbox run
          // 46732593388), so there a refusal for that reason passes too.
          final mayRefuse =
              (Platform.isAndroid || Platform.isMacOS) &&
              delegate == Delegate.gpu &&
              model.name.startsWith('BlazeFace Sparse');
          final FaceDetector detector;
          try {
            detector = await FaceDetector.create(
              FaceDetectorOptions(modelBytes: bytes, delegate: delegate),
            );
          } on TaskException catch (e) {
            if (!mayRefuse) rethrow;
            expect('$e', contains('not supported by the GPU delegate'));
            continue;
          }
          try {
            final result = await detector.detect(frame.image);
            expect(result.detections, hasLength(1), reason: '$delegate');
          } finally {
            await detector.dispose();
          }
        }
      });
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
