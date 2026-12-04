import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:test/test.dart';

// Hand Landmarker, Gesture Recognizer, Pose Landmarker, Face Detector, Image
// Embedder and Holistic Landmarker on Linux's GPU, which Google's 1.3.0 Linux library runs on
// its statically linked LiteRT GPU accelerator (OpenGL ES). Google's reference
// wheel does not run these on the Linux GPU, so each delegate is compared with Google's
// own output from its C API on the same host, library and decoder
// (tool/android_gpu_reference/android_gpu_reference.c, built for this host by
// tool/prepare_gpu_reference.py --c-api-tasks), as on Android
// (gallery/integration_test/sdk_android_gpu_test.dart).

/// Google's outputs on this host: `cpu.json` and `gpu.json`.
final _referenceDir = Platform.environment['MEDIAPIPE_C_API_REFERENCE_DIR'];

/// The same library on the same host decodes the same file into the same
/// tensor, so the package must reproduce Google's numbers to within float
/// noise, far below the CPU-to-GPU differences.
const _sameHost = 1e-4;

/// Box edges, in pixels.
const _boxPixels = 1;

const _fixtures = 'test/fixtures';

void main() {
  final skip = !Platform.isLinux
      ? 'Linux only'
      : _referenceDir == null
      ? "Compares with Google's C API output on this host "
            '(MEDIAPIPE_C_API_REFERENCE_DIR, from tool/prepare_gpu_reference.py '
            '--c-api-tasks).'
      : null;
  Map<String, dynamic> reference(String delegate) =>
      jsonDecode(File('$_referenceDir/$delegate.json').readAsStringSync())
          as Map<String, dynamic>;

  for (final subject in _subjects) {
    test(
      "Linux ${subject.name}: Google's C API output, CPU and GPU",
      skip: skip,
      () async {
        final cpuReference = subject.read(reference('cpu')[subject.name]);
        final gpuReference = subject.read(reference('gpu')[subject.name]);
        // Google's two delegates differ here, or the GPU check proves nothing.
        final split = _distance(cpuReference, gpuReference);
        expect(split, greaterThan(_sameHost), reason: 'CPU against GPU');
        final record = <String, Object?>{
          'task': subject.name,
          'reference_cpu_gpu': split,
        };
        for (final delegate in [Delegate.cpu, Delegate.gpu]) {
          final values = await subject.run(delegate);
          final own = delegate == Delegate.cpu ? cpuReference : gpuReference;
          final other = delegate == Delegate.cpu ? gpuReference : cpuReference;
          final error = _distance(own, values);
          record['${delegate.name}_error'] = error;
          record['${delegate.name}_to_other'] = _distance(other, values);
          expect(values.labels, own.labels, reason: delegate.name);
          expect(values.boxes.length, own.boxes.length);
          for (var i = 0; i < values.boxes.length; i++) {
            expect(
              (values.boxes[i] - own.boxes[i]).abs(),
              lessThanOrEqualTo(_boxPixels),
              reason: '${delegate.name} box value $i',
            );
          }
          expect(error, lessThan(_sameHost), reason: delegate.name);
          // Closer to Google's output for this delegate than the other's.
          expect(error, lessThan(_distance(other, values)));
        }
        // One machine-readable line per task, for the CI receipt.
        print('MEDIAPIPE_LINUX_C_API ${jsonEncode(record)}');
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }
}

/// One task's comparable output: numbers (landmarks, keypoints, scores),
/// whole-pixel box edges and labels.
final class _Values {
  _Values(this.numbers, this.boxes, this.labels);
  final List<double> numbers;
  final List<int> boxes;
  final List<String> labels;
}

/// Largest difference between two outputs' numbers; infinite when their
/// shapes differ.
double _distance(_Values a, _Values b) {
  if (a.numbers.length != b.numbers.length) return double.infinity;
  var worst = 0.0;
  for (var i = 0; i < a.numbers.length; i++) {
    worst = math.max(worst, (a.numbers[i] - b.numbers[i]).abs());
  }
  return worst;
}

final class _Subject {
  const _Subject({required this.name, required this.read, required this.run});
  final String name;
  final _Values Function(Object? json) read;
  final Future<_Values> Function(Delegate delegate) run;
}

List<double> _landmarkNumbers(Object? list) => [
  for (final point in list! as List)
    for (final value in point as List) (value as num).toDouble(),
];

List<double> _points(List<NormalizedLandmark> points) => [
  for (final p in points) ...[p.x, p.y, p.z],
];

List<double> _worldPoints(List<Landmark> points) => [
  for (final p in points) ...[p.x, p.y, p.z],
];

/// Holistic's landmark groups, in the order its C result lists them.
const _holisticGroups = [
  'face',
  'pose',
  'pose_world',
  'left_hand',
  'right_hand',
  'left_hand_world',
  'right_hand_world',
];

/// Holistic Landmarker on [sample] (a file under test/fixtures), with face
/// blendshapes when [blendshapes]: every landmark group, and the blendshape
/// scores and names. A group's length is part of the comparison, so a hand
/// found on one side only fails it.
_Subject _holistic(String name, String sample, {bool blendshapes = false}) =>
    _Subject(
      name: name,
      read: (json) {
        final map = json! as Map;
        return _Values(
          [
            for (final group in _holisticGroups) ...[
              (map[group] as List).length.toDouble(),
              ..._landmarkNumbers(map[group]),
            ],
            for (final c in map['blendshapes'] as List)
              ((c as Map)['score'] as num).toDouble(),
          ],
          const [],
          [
            for (final c in map['blendshapes'] as List)
              (c as Map)['name'] as String,
          ],
        );
      },
      run: (delegate) async {
        final task = await HolisticLandmarker.create(
          HolisticLandmarkerOptions(
            modelPath: 'models/holistic_landmarker.task',
            delegate: delegate,
            outputFaceBlendshapes: blendshapes,
          ),
        );
        try {
          final r = await task.detect(
            VisionImage.fromFile('$_fixtures/$sample'),
          );
          final groups = [
            _points(r.faceLandmarks),
            _points(r.poseLandmarks),
            _worldPoints(r.poseWorldLandmarks),
            _points(r.leftHandLandmarks),
            _points(r.rightHandLandmarks),
            _worldPoints(r.leftHandWorldLandmarks),
            _worldPoints(r.rightHandWorldLandmarks),
          ];
          final shapes = r.faceBlendshapes ?? const <MediaPipeCategory>[];
          return _Values(
            [
              for (final group in groups) ...[group.length / 3, ...group],
              for (final c in shapes) c.score,
            ],
            const [],
            [for (final c in shapes) c.categoryName ?? ''],
          );
        } finally {
          await task.dispose();
        }
      },
    );

final _subjects = [
  _Subject(
    name: 'hand',
    read: (json) {
      final hands = (json! as Map)['hands'] as List;
      return _Values(
        [
          for (final hand in hands) ...[
            for (final c in (hand as Map)['handedness'] as List)
              ((c as Map)['score'] as num).toDouble(),
            ..._landmarkNumbers(hand['landmarks']),
          ],
        ],
        const [],
        [
          for (final hand in hands)
            for (final c in (hand as Map)['handedness'] as List)
              (c as Map)['name'] as String,
        ],
      );
    },
    run: (delegate) async {
      final task = await HandLandmarker.create(
        HandLandmarkerOptions(
          modelPath: 'models/hand_landmarker.task',
          delegate: delegate,
        ),
      );
      try {
        final r = await task.detect(
          VisionImage.fromFile('$_fixtures/landmark_tasks/thumb_up.jpg'),
        );
        return _Values(
          [
            for (var i = 0; i < r.handLandmarks.length; i++) ...[
              for (final c in r.handedness[i]) c.score,
              ..._points(r.handLandmarks[i]),
            ],
          ],
          const [],
          [
            for (final hand in r.handedness)
              for (final c in hand) c.categoryName ?? '',
          ],
        );
      } finally {
        await task.dispose();
      }
    },
  ),
  _Subject(
    name: 'gesture',
    read: (json) {
      final hands = (json! as Map)['hands'] as List;
      return _Values(
        [
          for (final hand in hands) ...[
            ((((hand as Map)['gestures'] as List).first as Map)['score'] as num)
                .toDouble(),
            for (final c in hand['handedness'] as List)
              ((c as Map)['score'] as num).toDouble(),
            ..._landmarkNumbers(hand['landmarks']),
          ],
        ],
        const [],
        [
          for (final hand in hands) ...[
            (((hand as Map)['gestures'] as List).first as Map)['name']
                as String,
            for (final c in hand['handedness'] as List)
              (c as Map)['name'] as String,
          ],
        ],
      );
    },
    run: (delegate) async {
      final task = await GestureRecognizer.create(
        GestureRecognizerOptions(
          modelPath: 'models/gesture_recognizer.task',
          delegate: delegate,
        ),
      );
      try {
        final r = await task.recognize(
          VisionImage.fromFile('$_fixtures/landmark_tasks/thumb_up.jpg'),
        );
        return _Values(
          [
            for (var i = 0; i < r.handLandmarks.length; i++) ...[
              r.gestures[i].first.score,
              for (final c in r.handedness[i]) c.score,
              ..._points(r.handLandmarks[i]),
            ],
          ],
          const [],
          [
            for (var i = 0; i < r.handLandmarks.length; i++) ...[
              r.gestures[i].first.categoryName ?? '',
              for (final c in r.handedness[i]) c.categoryName ?? '',
            ],
          ],
        );
      } finally {
        await task.dispose();
      }
    },
  ),
  _Subject(
    name: 'pose',
    read: (json) => _Values(
      [
        for (final pose in (json! as Map)['poses'] as List)
          ..._landmarkNumbers(pose),
      ],
      const [],
      const [],
    ),
    run: (delegate) async {
      final task = await PoseLandmarker.create(
        PoseLandmarkerOptions(
          modelPath: 'models/pose_landmarker_lite.task',
          delegate: delegate,
        ),
      );
      try {
        final r = await task.detect(
          VisionImage.fromFile('$_fixtures/landmark_tasks/pose.jpg'),
        );
        return _Values(
          [for (final pose in r.poseLandmarks) ..._points(pose)],
          const [],
          const [],
        );
      } finally {
        await task.dispose();
      }
    },
  ),
  _Subject(
    name: 'face',
    read: (json) {
      final detections = (json! as Map)['detections'] as List;
      return _Values(
        [
          for (final d in detections) ...[
            ((d as Map)['score'] as num).toDouble(),
            ..._landmarkNumbers(d['keypoints']),
          ],
        ],
        [
          for (final d in detections)
            for (final edge in (d as Map)['box'] as List) edge as int,
        ],
        const [],
      );
    },
    run: (delegate) async {
      final task = await FaceDetector.create(
        FaceDetectorOptions(
          modelPath: 'models/blaze_face_short_range.tflite',
          delegate: delegate,
        ),
      );
      try {
        final r = await task.detect(
          VisionImage.fromFile('$_fixtures/face_detection/landmark-ex1.jpg'),
        );
        return _Values(
          [
            for (final d in r.detections) ...[
              d.categories.first.score,
              for (final k in d.keypoints) ...[k.x, k.y],
            ],
          ],
          [
            for (final d in r.detections) ...[
              d.boundingBox.left,
              d.boundingBox.top,
              d.boundingBox.right,
              d.boundingBox.bottom,
            ],
          ],
          const [],
        );
      } finally {
        await task.dispose();
      }
    },
  ),
  _Subject(
    name: 'embedder',
    read: (json) => _Values(
      [
        for (final embedding in (json! as Map)['embeddings'] as List)
          for (final value in embedding as List) (value as num).toDouble(),
      ],
      const [],
      const [],
    ),
    run: (delegate) async {
      final task = await ImageEmbedder.create(
        ImageEmbedderOptions(
          modelPath: 'models/mobilenet_v3_small.tflite',
          delegate: delegate,
        ),
      );
      try {
        final r = await task.embed(
          VisionImage.fromFile('$_fixtures/face_detection/landmark-ex1.jpg'),
        );
        return _Values(
          [for (final embedding in r.embeddings) ...embedding.floatEmbedding!],
          const [],
          const [],
        );
      } finally {
        await task.dispose();
      }
    },
  ),
  // The body with both hands; the portrait for the face and its
  // blendshapes, whose model opens on Linux's GPU with Google's 1.3.0
  // library.
  _holistic('holistic', 'landmark_tasks/pose.jpg'),
  _holistic(
    'holistic_face',
    'face_detection/landmark-ex1.jpg',
    blendshapes: true,
  ),
];
