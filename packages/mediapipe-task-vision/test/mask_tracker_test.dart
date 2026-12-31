// A task's close waits for Google's usage-logging upload, which gives up after
// 60 s, so a slow reply holds a test past the default 30 s without any real
// work. 3 minutes matches CI's --timeout 180s.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:test/test.dart';

// Mask Tracker on Google's model, against two references of one scenario
// (tool/mask_tracker_scenario.py; fixtures/mask_tracker/README.md):
//
// - c_api_reference.json: what Google's C API answers when called without
//   this package (tool/generate_mask_tracker_c_api_reference.py). It proves
//   the bindings, the worker and the result copy, not Google's Python.
// - official_reference.json: what Google's Python API answers
//   (tool/generate_mask_tracker_reference.py). It is not checked in: CI
//   makes it on the runner (tool/test_mask_tracker.py), and without it the
//   test is skipped.
//
// MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR names a folder of references made on
// this machine, which the package must repeat exactly; a reference it lacks
// is read from the fixtures. MEDIAPIPE_REQUIRE_MASK_TRACKER_REFERENCE=1, which
// CI sets, turns a missing model or Python reference from a skip into a
// failure.

const fixtures = 'test/fixtures/mask_tracker';
const model = 'models/edgetam_S512_m2_fp16.task';
const _width = 256, _height = 192;

/// The clip's seven frames; the last has no shape, so every object is lost
/// on it.
const _frames = 7, _plain = 6;

final _required =
    Platform.environment['MEDIAPIPE_REQUIRE_MASK_TRACKER_REFERENCE'] == '1';

final String? _missingModel = _required || File(model).existsSync()
    ? null
    : 'No Mask Tracker model at $model; run '
          '`dart tool/download_models.dart mask_tracker`.';

final _sameHostDirectory =
    Platform.environment['MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR'];

/// The reference [name] made on this machine, when there is one.
File? _sameHostFile(String name) {
  if (_sameHostDirectory == null) return null;
  final file = File('$_sameHostDirectory/$name');
  return file.existsSync() ? file : null;
}

File _referenceFile(String name) =>
    _sameHostFile(name) ?? File('$fixtures/$name');

/// Frame [index] of the scenario's clip, as tool/mask_tracker_scenario.py
/// makes it: a textured background, a red disc moving right, a cyan square
/// moving down and a yellow rectangle; or, for [_plain], one flat color
/// without any of them.
///
/// [width] and [height] keep the frame's top left pixels only.
Uint8List clipFrame(int index, {int width = _width, int height = _height}) {
  final pixels = Uint8List(width * height * 3);
  if (index == _plain) {
    for (var i = 0; i < pixels.length; i += 3) {
      pixels.setRange(i, i + 3, const [50, 70, 90]);
    }
    return pixels;
  }
  final discX = 70 + 6 * index, squareTop = 100 + 4 * index;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = x - discX, dy = y - 80;
      final List<int> color;
      if (dx * dx + dy * dy < 900) {
        color = const [230, 60, 40];
      } else if (x >= 170 && x < 220 && y >= squareTop && y < squareTop + 50) {
        color = const [30, 200, 240];
      } else if (x >= 110 && x < 150 && y >= 130 && y < 175) {
        color = const [240, 220, 40];
      } else {
        color = [
          40 + (x * 3 + y) % 32,
          60 + (x + y * 2) % 32,
          80 + (x * 2 + y * 3) % 32,
        ];
      }
      pixels.setRange((y * width + x) * 3, (y * width + x) * 3 + 3, color);
    }
  }
  return pixels;
}

/// A frame's [width] by [height] RGB pixels as an image of [format], with
/// [padding] bytes after each row.
VisionImage clipImage(
  Uint8List rgb,
  int width,
  int height, {
  VisionPixelFormat format = VisionPixelFormat.rgb,
  int padding = 0,
}) {
  final channels = format.channels;
  final stride = width * channels + padding;
  final bytes = Uint8List(height * stride)..fillRange(0, height * stride, 197);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final source = (y * width + x) * 3;
      final target = y * stride + x * channels;
      final bgra = format == VisionPixelFormat.bgra;
      bytes[target] = rgb[source + (bgra ? 2 : 0)];
      bytes[target + 1] = rgb[source + 1];
      bytes[target + 2] = rgb[source + (bgra ? 0 : 2)];
      if (channels == 4) bytes[target + 3] = 255;
    }
  }
  return VisionImage.fromPixels(
    pixels: bytes,
    width: width,
    height: height,
    format: format,
    bytesPerRow: stride,
  );
}

/// The size of [scenario]'s frames: the clip's, or its top left part.
(int, int) _frameSize(Map<String, dynamic> scenario) {
  final size = (scenario['frame_size'] as List).cast<int>();
  return (size[0], size[1]);
}

List<NormalizedKeypoint> _points(dynamic values) => [
  for (final dynamic point in values as List)
    NormalizedKeypoint(
      x: (point[0] as num).toDouble(),
      y: (point[1] as num).toDouble(),
    ),
];

ObjectSelection _objectSelection(Map<String, dynamic> step) {
  final box = step['box'] as Map<String, dynamic>?;
  return ObjectSelection(
    positivePoints: _points(step['positive']),
    negativePoints: _points(step['negative']),
    box: box == null
        ? null
        : RectF(
            left: (box['left'] as num).toDouble(),
            top: (box['top'] as num).toDouble(),
            right: (box['right'] as num).toDouble(),
            bottom: (box['bottom'] as num).toDouble(),
          ),
  );
}

StrokeSelection _strokeSelection(Map<String, dynamic> step) => StrokeSelection(
  positiveStrokes: [
    for (final dynamic stroke in step['positive_strokes'])
      MaskTrackerStroke(_points(stroke)),
  ],
  negativeStrokes: [
    for (final dynamic stroke in step['negative_strokes'])
      MaskTrackerStroke(_points(stroke)),
  ],
);

MaskTrackerOptions _options(
  Map<String, dynamic> scenario, {
  Uint8List? modelBytes,
}) => MaskTrackerOptions(
  modelPath: modelBytes == null ? model : null,
  modelBytes: modelBytes,
  maskType: MaskTrackerMaskType.values.byName(scenario['mask_type'] as String),
  maskColors: [
    for (final dynamic color in scenario['mask_colors'])
      MaskColor(
        (color[0] as num).toDouble(),
        (color[1] as num).toDouble(),
        (color[2] as num).toDouble(),
        (color[3] as num).toDouble(),
      ),
  ],
  enableRoiTracking: scenario['enable_roi_tracking'] as bool,
);

Uint8List _unpack(Map<String, dynamic> packed) {
  final bytes = Uint8List.fromList(
    gzip.decode(base64.decode(packed['gzip_base64'] as String)),
  );
  expect(sha256.convert(bytes).toString(), packed['sha256']);
  return bytes;
}

/// This host's CPU as the generators name it (/proc/cpuinfo's model name, or
/// macOS's `machdep.cpu.brand_string`), or null where neither exists.
String? _hostCpu() {
  final cpuinfo = File('/proc/cpuinfo');
  if (cpuinfo.existsSync()) {
    for (final line in cpuinfo.readAsLinesSync()) {
      if (line.startsWith('model name')) return line.split(':').last.trim();
    }
  }
  if (Platform.isMacOS) {
    final brand = Process.runSync('sysctl', ['-n', 'machdep.cpu.brand_string']);
    if (brand.exitCode == 0) return (brand.stdout as String).trim();
  }
  return null;
}

/// A reference and how strictly this host is held to it.
///
/// Google's CPU inference (XNNPACK) picks its kernels by CPU, so only the CPU
/// a reference was made on is expected to repeat it. There every value must be
/// equal: on the C API reference's host (an AMD EPYC 7B12, Linux x64,
/// December 25, 2026) the package repeated it bit for bit in every run, and
/// on GitHub's Linux x64, Linux arm64 and macOS arm64 runners it repeated
/// both the C API reference and Google's Python API reference made there bit
/// for bit, so nothing is allowed for, and a failure prints the differences.
/// Another CPU gets [_sanity] bounds, which are not measured tolerances.
final class Reference {
  Reference(this.name, this.json, {required bool sameHost})
    : exact =
          sameHost ||
          ((json['host'] as Map<String, dynamic>)['cpu'] == _hostCpu() &&
              (json['host'] as Map<String, dynamic>)['target'] ==
                  switch (Abi.current()) {
                    Abi.linuxX64 => 'linux/x64',
                    Abi.linuxArm64 => 'linux/arm64',
                    Abi.macosArm64 => 'macos/arm64',
                    _ => null,
                  });

  final String name;
  final Map<String, dynamic> json;

  /// Whether this host must repeat the reference exactly.
  final bool exact;

  /// The largest differences seen, printed when the suite ends.
  final worst = <String, double>{};

  /// Where the first value that differs was seen.
  String? firstDifference;

  void record(String what, double difference, String where) {
    worst[what] = math.max(worst[what] ?? 0, difference);
    if (difference != 0) firstDifference ??= '$what at $where';
  }

  /// Fails an [exact] reference that the package did not repeat, after the
  /// whole test, so that the failure names every kind of difference.
  void expectRepeated() {
    if (!exact) return;
    expect(
      worst.values.every((difference) => difference == 0),
      isTrue,
      reason:
          '$name was made on this machine or CPU, so every value must be '
          'equal. Largest differences: $worst; first: $firstDifference',
    );
  }

  Map<String, dynamic> scenario(String name) => (json['cases'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((scenario) => scenario['name'] == name);
}

/// What a CPU other than the reference's may differ by, where no reference
/// was made on this machine (CI makes one on each runner, so it never uses
/// these). They catch a wrong object, box or mask; they are not measured
/// tolerances, since only one CPU has run the task.
const _sanity = (box: 0.02, iouPrediction: 0.05, maskIou: 0.95);

/// Compares one frame's [actual] result with the reference's [expected].
void compareResult(
  MaskTrackerResult actual,
  Map<String, dynamic> expected,
  Reference reference,
  String where,
) {
  expect(actual.timestampMilliseconds, expected['timestamp'], reason: where);
  expect(actual.imageWidth, expected['width'], reason: where);
  expect(actual.imageHeight, expected['height'], reason: where);
  final objects = (expected['objects'] as List).cast<Map<String, dynamic>>();
  expect(
    actual.objects.map((object) => object.id),
    objects.map((object) => object['id']),
    reason: where,
  );
  for (var i = 0; i < objects.length; i++) {
    final object = actual.objects[i], wanted = objects[i];
    final at = '$where, object ${object.id}';
    final score = (wanted['score'] as num).toDouble();
    final iou = (wanted['iou_prediction'] as num).toDouble();
    final box = wanted['bounding_box'] as Map<String, dynamic>;
    final edges = {
      'left': object.boundingBox.left,
      'top': object.boundingBox.top,
      'right': object.boundingBox.right,
      'bottom': object.boundingBox.bottom,
    };
    reference.record('score', (object.score - score).abs(), at);
    reference.record('iou_prediction', (object.iouPrediction - iou).abs(), at);
    for (final MapEntry(key: edge, :value) in edges.entries) {
      reference.record(
        'box',
        (value - (box[edge] as num).toDouble()).abs(),
        '$at $edge',
      );
    }
    // An exact reference is checked once the test ends (expectRepeated).
    if (!reference.exact) {
      // Tracked or lost alike: a score is a logit, negative when lost.
      expect(object.score > 0, score > 0, reason: at);
      expect(
        object.iouPrediction,
        closeTo(iou, _sanity.iouPrediction),
        reason: at,
      );
      for (final MapEntry(key: edge, :value) in edges.entries) {
        expect(
          value,
          closeTo(box[edge] as num, _sanity.box),
          reason: '$at $edge',
        );
      }
    }
    final mask = wanted['mask'] as Map<String, dynamic>?;
    if (mask == null) {
      expect(object.mask, isNull, reason: at);
      continue;
    }
    expect(object.mask!.width, mask['width'], reason: at);
    expect(object.mask!.height, mask['height'], reason: at);
    final values = object.mask!.values;
    expect(
      values.every((value) => value == 0 || value == 255),
      isTrue,
      reason: at,
    );
    _expectMaskFillsBox(object, at);
    final reference255 = _unpack(mask);
    var differing = 0, both = 0, either = 0;
    for (var p = 0; p < values.length; p++) {
      if (values[p] != reference255[p]) differing++;
      if (values[p] != 0 && reference255[p] != 0) both++;
      if (values[p] != 0 || reference255[p] != 0) either++;
    }
    reference.record('mask pixels', differing.toDouble(), at);
    if (!reference.exact) {
      expect(
        either == 0 ? 1.0 : both / either,
        greaterThanOrEqualTo(_sanity.maskIou),
        reason: '$at: mask intersection over union',
      );
    }
  }
  final category = expected['category_mask'] as Map<String, dynamic>?;
  if (category == null) {
    expect(actual.categoryMask, isNull, reason: where);
    return;
  }
  expect(actual.categoryMask!.width, category['width'], reason: where);
  expect(actual.categoryMask!.height, category['height'], reason: where);
  final rgba = actual.categoryMask!.rgba, wanted = _unpack(category);
  var differing = 0;
  for (var p = 0; p < rgba.length; p += 4) {
    if (rgba[p] != wanted[p] ||
        rgba[p + 1] != wanted[p + 1] ||
        rgba[p + 2] != wanted[p + 2] ||
        rgba[p + 3] != wanted[p + 3]) {
      differing++;
    }
  }
  reference.record('category mask pixels', differing.toDouble(), where);
  if (!reference.exact) {
    // As a share of the image; an object's edge may move by a pixel.
    expect(
      differing / (rgba.length ~/ 4),
      lessThanOrEqualTo(1 - _sanity.maskIou),
      reason: '$where: category mask pixels that differ',
    );
  }
}

/// On every host, a tracked object's mask covers what Google's box for it
/// says, within a pixel: a mask copied with the wrong row length, or a box
/// read in the wrong field order, would not. The reference's own masks and
/// boxes differ by 0.37 pixels at most (Linux x64), and a mask cannot say
/// more than a pixel.
void _expectMaskFillsBox(TrackedObject object, String where) {
  final ObjectMask(:width, :height, :values) = object.mask!;
  var left = width, top = height, right = 0, bottom = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (values[y * width + x] == 0) continue;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + 1);
      bottom = math.max(bottom, y + 1);
    }
  }
  final box = object.boundingBox;
  if (right == 0) {
    // An empty mask is a lost object's: a negative score and, as Google's
    // header says, an all-zero box (the scenario's frame without shapes).
    expect(object.score, isNegative, reason: where);
    expect(
      box,
      const RectF(left: 0, top: 0, right: 0, bottom: 0),
      reason: where,
    );
    return;
  }
  expect(object.score, isPositive, reason: where);
  expect(left, closeTo(box.left * width, 1), reason: '$where: mask left');
  expect(top, closeTo(box.top * height, 1), reason: '$where: mask top');
  expect(right, closeTo(box.right * width, 1), reason: '$where: mask right');
  expect(
    bottom,
    closeTo(box.bottom * height, 1),
    reason: '$where: mask bottom',
  );
}

/// Makes [scenario]'s calls on [tracker] in order, as the reference's
/// generator made them, and compares each frame's result.
Future<void> runScenario(
  MaskTracker tracker,
  Map<String, dynamic> scenario,
  Reference reference, {
  int? steps,
  VisionPixelFormat format = VisionPixelFormat.rgb,
  int padding = 0,
}) async {
  final (width, height) = _frameSize(scenario);
  final all = (scenario['steps'] as List).cast<Map<String, dynamic>>();
  for (final (index, step) in all.take(steps ?? all.length).indexed) {
    final where = '${reference.name}, ${scenario['name']}, step $index';
    switch (step['call'] as String) {
      case 'addObject':
        await tracker.addObject(step['id'] as int, _objectSelection(step));
      case 'updateObject':
        await tracker.updateObject(step['id'] as int, _objectSelection(step));
      case 'addObjectFromStrokes':
        await tracker.addObjectFromStrokes(
          step['id'] as int,
          _strokeSelection(step),
        );
      case 'updateObjectFromStrokes':
        await tracker.updateObjectFromStrokes(
          step['id'] as int,
          _strokeSelection(step),
        );
      case 'removeObject':
        await tracker.removeObject(step['id'] as int);
      case 'reset':
        await tracker.reset();
      case 'supportsStrokes':
        expect(
          await tracker.supportsStrokes(),
          step['supported'],
          reason: where,
        );
      case 'track':
        compareResult(
          await tracker.trackForVideo(
            clipImage(
              clipFrame(step['frame'] as int, width: width, height: height),
              width,
              height,
              format: format,
              padding: padding,
            ),
            timestampMilliseconds: step['timestamp'] as int,
          ),
          step['result'] as Map<String, dynamic>,
          reference,
          where,
        );
      case final call:
        fail('$where: unknown call $call');
    }
  }
}

void main() {
  final references = <Reference>[];

  // The references the running test loaded.
  final loaded = <Reference>[];
  tearDown(() {
    final checked = [...loaded];
    loaded.clear();
    for (final reference in checked) {
      reference.expectRepeated();
    }
  });

  Reference load(String file, String name) {
    if (!_referenceFile(file).existsSync()) {
      fail(
        'No $file under ${_sameHostDirectory ?? fixtures}: '
        'tool/test_mask_tracker.py makes it.',
      );
    }
    final reference = Reference(
      name,
      jsonDecode(_referenceFile(file).readAsStringSync())
          as Map<String, dynamic>,
      sameHost: _sameHostFile(file) != null,
    );
    loaded.add(reference);
    references.add(reference);
    // The reference was made with the pinned model on the clip made here.
    expect(reference.json['model_sha256'], VisionModels.maskTracker.sha256);
    expect(
      sha256.convert(File(model).readAsBytesSync()).toString(),
      VisionModels.maskTracker.sha256,
    );
    final clip = reference.json['frames'] as Map<String, dynamic>;
    expect([clip['width'], clip['height']], [_width, _height]);
    expect([
      for (var i = 0; i < _frames; i++) sha256.convert(clipFrame(i)).toString(),
    ], clip['sha256']);
    return reference;
  }

  tearDownAll(() {
    for (final reference in references) {
      // ignore: avoid_print
      print(
        'Mask Tracker against ${reference.name} '
        '(${reference.json['runtime']}, made on '
        '${(reference.json['host'] as Map)['cpu']}; '
        '${reference.exact ? 'held to equality' : 'another CPU and no reference made here: held only to '
                  'sanity bounds, which are not measured tolerances'}'
        '): largest differences ${reference.worst}',
      );
    }
  });

  Future<void> every(Reference reference) async {
    for (final dynamic value in reference.json['cases']) {
      final scenario = value as Map<String, dynamic>;
      final tracker = await MaskTracker.create(_options(scenario));
      try {
        await runScenario(tracker, scenario, reference);
      } finally {
        await tracker.dispose();
      }
    }
  }

  test(
    "every call and every mask type match Google's C API, called without "
    'the package',
    skip: _missingModel,
    () => every(load('c_api_reference.json', "Google's C API")),
  );

  test(
    "every call and every mask type match Google's Python API",
    skip:
        _missingModel ??
        (_required || _referenceFile('official_reference.json').existsSync()
            ? null
            : "No reference from Google's Python API here: "
                  'tool/test_mask_tracker.py makes one with the pinned '
                  'mediapipe 1.5.0 wheel and runs this test against it.'),
    () => every(load('official_reference.json', "Google's Python API")),
  );

  test(
    'padded RGB, RGBA and BGRA frames and model bytes give the same results',
    skip: _missingModel,
    () async {
      final reference = load('c_api_reference.json', "Google's C API (inputs)");
      final scenario = reference.scenario('object_masks');
      final bytes = File(model).readAsBytesSync();
      for (final (format, padding) in [
        (VisionPixelFormat.rgb, 1),
        (VisionPixelFormat.rgba, 0),
        (VisionPixelFormat.rgba, 64),
        (VisionPixelFormat.bgra, 3),
      ]) {
        final tracker = await MaskTracker.create(
          _options(scenario, modelBytes: bytes),
        );
        try {
          // Up to the second frame: two objects, followed for one frame.
          await runScenario(
            tracker,
            scenario,
            reference,
            steps: 5,
            format: format,
            padding: padding,
          );
        } finally {
          await tracker.dispose();
        }
      }
    },
  );

  test(
    "Google's refusals arrive as TaskExceptions and leave the session usable",
    skip: _missingModel,
    () async {
      final reference = load('c_api_reference.json', "Google's C API (errors)");
      final scenario = reference.scenario('object_masks');
      final tracker = await MaskTracker.create(_options(scenario));
      addTearDown(tracker.dispose);
      final point = ObjectSelection(
        positivePoints: [const NormalizedKeypoint(x: .27, y: .42)],
      );
      Matcher refusal(int status, String message) => throwsA(
        isA<TaskException>()
            .having((error) => error.statusCode, 'statusCode', status)
            .having((error) => error.message, 'message', contains(message)),
      );
      // Google's statuses: 5 is not found, 6 already exists, 3 an invalid
      // argument, 8 exhausted.
      await expectLater(tracker.updateObject(77, point), refusal(5, '77'));
      await expectLater(tracker.removeObject(77), refusal(5, '77'));
      await expectLater(
        tracker.updateObjectFromStrokes(
          77,
          StrokeSelection(
            positiveStrokes: [
              MaskTrackerStroke([const NormalizedKeypoint(x: .5, y: .5)]),
            ],
          ),
        ),
        refusal(5, '77'),
      );
      await tracker.addObject(77, point);
      await expectLater(tracker.addObject(77, point), refusal(6, '77'));
      // EdgeTAM has no stroke inputs, so strokes need a positive one.
      await expectLater(
        tracker.addObjectFromStrokes(
          78,
          StrokeSelection(
            negativeStrokes: [
              MaskTrackerStroke([const NormalizedKeypoint(x: .5, y: .5)]),
            ],
          ),
        ),
        refusal(3, 'positive stroke'),
      );
      await expectLater(
        tracker.trackForVideo(
          VisionImage.fromFile('missing-mask-tracker-frame.png'),
          timestampMilliseconds: 0,
        ),
        throwsA(isA<TaskException>()),
      );
      // Google tracks at most 15 objects with this model.
      await tracker.removeObject(77);
      for (var id = 100; id < 115; id++) {
        await tracker.addObject(id, point);
      }
      await expectLater(tracker.addObject(115, point), refusal(8, '15'));
      // None of it disturbed the session: a new clip gives the reference's
      // results.
      await tracker.reset();
      await runScenario(tracker, scenario, reference, steps: 5);
    },
  );

  test(
    'queued calls keep their order and drain on disposal',
    skip: _missingModel,
    () async {
      final reference = load('c_api_reference.json', "Google's C API (queue)");
      final scenario = reference.scenario('object_masks');
      final steps = (scenario['steps'] as List).cast<Map<String, dynamic>>();
      final tracker = await MaskTracker.create(_options(scenario));
      addTearDown(tracker.dispose);
      // The scenario's two objects and first two frames, without waiting
      // for any answer before the next call or before dispose().
      final first = tracker.addObject(1, _objectSelection(steps[1]));
      final second = tracker.addObject(2, _objectSelection(steps[2]));
      final results = [
        for (final step in steps.sublist(3, 5))
          tracker.trackForVideo(
            clipImage(clipFrame(step['frame'] as int), _width, _height),
            timestampMilliseconds: step['timestamp'] as int,
          ),
      ];
      final closing = tracker.dispose();
      expect(identical(closing, tracker.dispose()), isTrue);
      await expectLater(
        tracker.trackForVideo(
          clipImage(clipFrame(2), _width, _height),
          timestampMilliseconds: 66,
        ),
        throwsStateError,
      );
      await first;
      await second;
      for (final (index, result) in (await Future.wait(results)).indexed) {
        compareResult(
          result,
          steps[3 + index]['result'] as Map<String, dynamic>,
          reference,
          'queued frame $index',
        );
        // Results outlive the task and cannot be changed.
        expect(
          () => result.objects[0].mask!.values[0] = 1,
          throwsUnsupportedError,
        );
      }
      await closing;
    },
  );

  test(
    'an unavailable delegate and a corrupt model fail without disabling '
    'later use',
    skip: _missingModel,
    () async {
      final reference = load('c_api_reference.json', "Google's C API (create)");
      final scenario = reference.scenario('no_masks_no_roi_tracking');
      await expectLater(
        MaskTracker.create(
          MaskTrackerOptions(modelPath: model, delegate: Delegate.gpu),
        ),
        throwsA(isA<RuntimeUnavailableException>()),
      );
      await expectLater(
        MaskTracker.create(
          MaskTrackerOptions(modelBytes: Uint8List.fromList([1, 2, 3])),
        ),
        throwsA(isA<TaskException>()),
      );
      final tracker = await MaskTracker.create(_options(scenario));
      addTearDown(tracker.dispose);
      await runScenario(tracker, scenario, reference);
    },
  );
}
