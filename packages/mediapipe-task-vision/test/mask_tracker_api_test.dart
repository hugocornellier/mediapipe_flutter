import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:mediapipe_vision/platform_interface.dart';
import 'package:mediapipe_vision/src/io/native_mask_tracker.dart';
import 'package:mediapipe_vision/src/io/native_vision_task.dart'
    show checkVisionCall;
import 'package:mediapipe_vision/src/third_party/mediapipe/vision_bindings.dart'
    as mp;
import 'package:test/test.dart';

// Mask Tracker without a model: what the options and selections accept, the
// order and the checks of the task's calls (on a fake backend), the C structs
// the native side fills, and the copy of Google's result.
// test/mask_tracker_test.dart runs the model.

final _model = Uint8List.fromList([1, 2, 3]);

NormalizedKeypoint _point(double x, double y) => NormalizedKeypoint(x: x, y: y);

final _frame = VisionImage.fromPixels(
  pixels: Uint8List(2 * 2 * 3),
  width: 2,
  height: 2,
  format: VisionPixelFormat.rgb,
);

/// Records every call, and answers a frame with its timestamp.
final class _Backend implements MaskTrackerBackend {
  final calls = <String>[];
  var disposals = 0;

  Future<void> _record(String call) async => calls.add(call);

  @override
  Future<void> addObject(int id, ObjectSelection selection) =>
      _record('add $id $selection');

  @override
  Future<void> addObjectFromStrokes(int id, StrokeSelection strokes) =>
      _record('addStrokes $id $strokes');

  @override
  Future<void> updateObject(int id, ObjectSelection selection) =>
      _record('update $id $selection');

  @override
  Future<void> updateObjectFromStrokes(int id, StrokeSelection strokes) =>
      _record('updateStrokes $id $strokes');

  @override
  Future<void> removeObject(int id) => _record('remove $id');

  @override
  Future<void> reset() => _record('reset');

  @override
  Future<bool> supportsStrokes() async {
    calls.add('supportsStrokes');
    return true;
  }

  @override
  Future<MaskTrackerResult> trackForVideo(
    VisionImage image,
    int timestampMilliseconds,
  ) async {
    calls.add('track $timestampMilliseconds');
    return MaskTrackerResult(
      objects: const [],
      imageWidth: image.width!,
      imageHeight: image.height!,
      timestampMilliseconds: timestampMilliseconds,
    );
  }

  @override
  Future<void> dispose() async {
    disposals++;
    calls.add('dispose');
  }
}

/// Whether this host's capability query admits the task on the CPU, which
/// `MaskTracker.create` asks before it reaches a backend.
Future<bool> _offeredHere() async => (await queryMaskTrackerCapabilities())
    .supportedDelegates
    .contains(Delegate.cpu);

void main() {
  tearDown(() => maskTrackerBackendFactory = null);

  test("options default to Google's settings and own their lists", () {
    expect(() => MaskTrackerOptions(), throwsArgumentError);
    expect(
      () => MaskTrackerOptions(modelBytes: _model, modelPath: 'model.task'),
      throwsArgumentError,
    );
    final defaults = MaskTrackerOptions(modelBytes: _model);
    expect(defaults.maskType, MaskTrackerMaskType.objectMasks);
    expect(defaults.enableRoiTracking, isTrue);
    expect(defaults.maskColors, isEmpty);
    expect(defaults.runningMode, RunningMode.video);
    expect(defaults.delegate, Delegate.cpu);
    final colors = [MaskColor(1, 0, 0), MaskColor(0, .5, 1, .25)];
    final options = MaskTrackerOptions(
      modelBytes: _model,
      maskType: MaskTrackerMaskType.categoryMask,
      maskColors: colors,
      enableRoiTracking: false,
    );
    colors.clear();
    expect(options.maskColors, [
      MaskColor(1, 0, 0, 1),
      MaskColor(0, .5, 1, .25),
    ]);
    expect(() => options.maskColors.clear(), throwsUnsupportedError);
    for (final bad in [-.1, 1.1, double.nan, double.infinity]) {
      expect(() => MaskColor(bad, 0, 0), throwsArgumentError);
      expect(() => MaskColor(0, 0, 0, bad), throwsArgumentError);
    }
    expect(MaskTrackerMaskType.values.map((type) => type.nativeValue), [
      mp.MpMaskTrackerMaskType.MP_MASK_TRACKER_MASK_TYPE_NONE.value,
      mp.MpMaskTrackerMaskType.MP_MASK_TRACKER_MASK_TYPE_OBJECT_MASKS.value,
      mp.MpMaskTrackerMaskType.MP_MASK_TRACKER_MASK_TYPE_CATEGORY_MASK.value,
    ]);
  });

  test("a selection takes what Google's runtime takes", () {
    const box = RectF(left: .1, top: .2, right: .3, bottom: .4);
    expect(box.width, closeTo(.2, 1e-12));
    expect(box.height, closeTo(.2, 1e-12));
    // Google refuses an empty selection, more than eight points with a box
    // counting as two, and a box that is not left to right and top to
    // bottom (MediaPipe 1.5.0, Linux x64); the package refuses them first.
    expect(() => ObjectSelection(), throwsArgumentError);
    final eight = [for (var i = 0; i < 8; i++) _point(i / 10, .5)];
    expect(ObjectSelection(positivePoints: eight).positivePoints, hasLength(8));
    expect(
      ObjectSelection(
        positivePoints: eight.sublist(0, 3),
        negativePoints: eight.sublist(3, 6),
        box: box,
      ).box,
      box,
    );
    expect(
      () => ObjectSelection(positivePoints: [...eight, _point(.9, .5)]),
      throwsArgumentError,
    );
    expect(
      () => ObjectSelection(
        positivePoints: eight.sublist(0, 4),
        negativePoints: eight.sublist(4, 7),
        box: box,
      ),
      throwsArgumentError,
    );
    for (final inverted in const [
      RectF(left: .3, top: .2, right: .1, bottom: .4),
      RectF(left: .1, top: .4, right: .3, bottom: .2),
      RectF(left: .1, top: .2, right: .1, bottom: .4),
    ]) {
      expect(() => ObjectSelection(box: inverted), throwsArgumentError);
    }
    expect(
      () => ObjectSelection(positivePoints: [_point(double.nan, .5)]),
      throwsArgumentError,
    );
    expect(
      () => ObjectSelection(negativePoints: [_point(.5, double.infinity)]),
      throwsArgumentError,
    );
    expect(
      () => ObjectSelection(
        box: const RectF(left: 0, top: 0, right: double.nan, bottom: 1),
      ),
      throwsArgumentError,
    );
    // Google takes points outside the frame and a selection of negative
    // points only, so the package passes them on.
    expect(
      ObjectSelection(positivePoints: [_point(1.5, -.2)]).positivePoints,
      hasLength(1),
    );
    expect(
      ObjectSelection(negativePoints: [_point(.5, .5)]).negativePoints,
      hasLength(1),
    );
    final points = [_point(.5, .5)];
    final selection = ObjectSelection(positivePoints: points);
    points.clear();
    expect(selection.positivePoints, hasLength(1));
    expect(() => selection.positivePoints.clear(), throwsUnsupportedError);
    expect(
      () => selection.negativePoints.add(_point(0, 0)),
      throwsUnsupportedError,
    );
  });

  test('a stroke selection needs a stroke with a point', () {
    expect(() => StrokeSelection(), throwsArgumentError);
    expect(
      () => StrokeSelection(positiveStrokes: [MaskTrackerStroke(const [])]),
      throwsArgumentError,
    );
    expect(
      () => MaskTrackerStroke([_point(.5, double.nan)]),
      throwsArgumentError,
    );
    // Whether negative strokes alone select anything is the model's to say.
    expect(
      StrokeSelection(
        negativeStrokes: [
          MaskTrackerStroke([_point(.5, .5)]),
        ],
      ).negativeStrokes,
      hasLength(1),
    );
    final points = [_point(.1, .2), _point(.3, .4)];
    final stroke = MaskTrackerStroke(points);
    points.clear();
    expect(stroke.points, hasLength(2));
    expect(() => stroke.points.clear(), throwsUnsupportedError);
    final strokes = [stroke];
    final selection = StrokeSelection(positiveStrokes: strokes);
    strokes.clear();
    expect(selection.positiveStrokes, hasLength(1));
    expect(() => selection.positiveStrokes.clear(), throwsUnsupportedError);
  });

  test('result values own their buffers', () {
    final values = Uint8List.fromList([0, 255, 255, 0, 0, 255]);
    final mask = ObjectMask(width: 3, height: 2, values: values);
    values[0] = 255;
    expect(mask.values, [0, 255, 255, 0, 0, 255]);
    expect(() => mask.values[0] = 1, throwsUnsupportedError);
    expect(
      () => ObjectMask(width: 2, height: 2, values: Uint8List(3)),
      throwsArgumentError,
    );
    final rgba = Uint8List(2 * 1 * 4)..[3] = 255;
    final color = ColorMask(width: 2, height: 1, rgba: rgba);
    rgba[3] = 0;
    expect(color.rgba[3], 255);
    expect(() => color.rgba[0] = 1, throwsUnsupportedError);
    expect(
      () => ColorMask(width: 2, height: 1, rgba: Uint8List(2)),
      throwsArgumentError,
    );
    final objects = [
      TrackedObject(
        id: 7,
        score: -1.5,
        iouPrediction: .25,
        boundingBox: const RectF(left: 0, top: 0, right: 0, bottom: 0),
        mask: mask,
      ),
    ];
    final result = MaskTrackerResult(
      objects: objects,
      categoryMask: color,
      imageWidth: 3,
      imageHeight: 2,
      timestampMilliseconds: 40,
    );
    objects.clear();
    expect(result.objects.single.id, 7);
    expect(() => result.objects.clear(), throwsUnsupportedError);
    expect(result.timestampMilliseconds, 40);
  });

  test(
    'calls reach the backend in call order, after the checks every call gets',
    () async {
      // On the backend directly, so that hosts where the capability query
      // refuses the task check the calls too.
      final backend = _Backend();
      final tracker = MaskTracker.onBackend(backend, Delegate.cpu);
      expect(tracker.delegate, Delegate.cpu);
      expect(tracker.runningMode, RunningMode.video);

      final selection = ObjectSelection(positivePoints: [_point(.5, .5)]);
      final strokes = StrokeSelection(
        positiveStrokes: [
          MaskTrackerStroke([_point(.1, .1)]),
        ],
      );
      // Queued without awaiting: the order of the calls is the order kept.
      final pending = <Future<Object?>>[
        tracker.addObject(1, selection),
        tracker.addObjectFromStrokes(2, strokes),
        tracker.trackForVideo(_frame, timestampMilliseconds: 0),
        tracker.updateObject(1, selection),
        tracker.updateObjectFromStrokes(2, strokes),
        tracker.removeObject(-3),
        tracker.trackForVideo(_frame, timestampMilliseconds: 33),
        tracker.supportsStrokes(),
      ];
      final answers = await Future.wait(pending);
      expect((answers[2] as MaskTrackerResult?)!.timestampMilliseconds, 0);
      expect(answers.last, isTrue);
      expect(backend.calls, [
        'add 1 $selection',
        'addStrokes 2 $strokes',
        'track 0',
        'update 1 $selection',
        'updateStrokes 2 $strokes',
        'remove -3',
        'track 33',
        'supportsStrokes',
      ]);
      backend.calls.clear();

      // A timestamp that does not increase, or a negative one, fails before
      // the backend.
      for (final timestamp in [33, 5, -1]) {
        await expectLater(
          tracker.trackForVideo(_frame, timestampMilliseconds: timestamp),
          throwsArgumentError,
        );
      }
      // A deferred image is a live stream's; it reserves no timestamp.
      await expectLater(
        tracker.trackForVideo(
          VisionImage.deferred(() => _frame),
          timestampMilliseconds: 34,
        ),
        throwsArgumentError,
      );
      await tracker.trackForVideo(_frame, timestampMilliseconds: 34);
      // An id is a C int.
      for (final id in [0x80000000, -0x80000001]) {
        await expectLater(
          tracker.addObject(id, selection),
          throwsArgumentError,
        );
        await expectLater(tracker.removeObject(id), throwsArgumentError);
      }
      await tracker.addObject(0x7fffffff, selection);
      await tracker.addObject(-0x80000000, selection);
      // reset() starts a new clip: any timestamp may follow, 0 included.
      await tracker.reset();
      await tracker.trackForVideo(_frame, timestampMilliseconds: 0);
      await expectLater(
        tracker.trackForVideo(_frame, timestampMilliseconds: 0),
        throwsArgumentError,
      );
      expect(backend.calls, [
        'track 34',
        'add 2147483647 $selection',
        'add -2147483648 $selection',
        'reset',
        'track 0',
      ]);
      backend.calls.clear();

      // Work accepted before dispose() reaches the backend before it; every
      // call after it fails, and repeated disposals are one.
      final last = tracker.trackForVideo(_frame, timestampMilliseconds: 10);
      final closing = tracker.dispose();
      expect(identical(closing, tracker.dispose()), isTrue);
      await expectLater(tracker.addObject(4, selection), throwsStateError);
      await expectLater(
        tracker.addObjectFromStrokes(4, strokes),
        throwsStateError,
      );
      await expectLater(tracker.updateObject(1, selection), throwsStateError);
      await expectLater(
        tracker.updateObjectFromStrokes(1, strokes),
        throwsStateError,
      );
      await expectLater(tracker.removeObject(1), throwsStateError);
      await expectLater(tracker.reset(), throwsStateError);
      await expectLater(tracker.supportsStrokes(), throwsStateError);
      await expectLater(
        tracker.trackForVideo(_frame, timestampMilliseconds: 20),
        throwsStateError,
      );
      await last;
      await closing;
      expect(backend.calls, ['track 10', 'dispose']);
      expect(backend.disposals, 1);
    },
  );

  test(
    'create opens the registered backend where the task is offered',
    () async {
      if (!await _offeredHere()) {
        markTestSkipped('Mask Tracker is not offered on this host.');
        return;
      }
      final backend = _Backend();
      MaskTrackerOptions? opened;
      maskTrackerBackendFactory = (options) async {
        opened = options;
        return backend;
      };
      final options = MaskTrackerOptions(modelBytes: _model);
      final tracker = await MaskTracker.create(options);
      expect(opened, same(options));
      await tracker.reset();
      await tracker.dispose();
      expect(backend.calls, ['reset', 'dispose']);
    },
  );

  // What Google's C API accepts and refuses, recorded without the package
  // by tool/generate_mask_tracker_c_api_reference.py (its `probes`): the
  // package's own checks refuse exactly the selections Google refuses.
  group("the package's checks against Google's recorded answers", () {
    final probes =
        (jsonDecode(
                  File(
                    'test/fixtures/mask_tracker/c_api_reference.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>)['probes']
            as Map<String, dynamic>;
    List<NormalizedKeypoint> points(dynamic values) => [
      for (final dynamic point in values as List)
        _point((point[0] as num).toDouble(), (point[1] as num).toDouble()),
    ];

    test('selections', () {
      final selections = (probes['selections'] as List)
          .cast<Map<String, dynamic>>();
      // Both kinds are recorded, or the comparison would say nothing.
      expect(
        selections.where((probe) => probe['refused'] as bool),
        hasLength(7),
      );
      expect(
        selections.where((probe) => !(probe['refused'] as bool)),
        hasLength(5),
      );
      for (final probe in selections) {
        final box = probe['box'] as Map<String, dynamic>?;
        ObjectSelection build() => ObjectSelection(
          positivePoints: points(probe['positive']),
          negativePoints: points(probe['negative']),
          box: box == null
              ? null
              : RectF(
                  left: (box['left'] as num).toDouble(),
                  top: (box['top'] as num).toDouble(),
                  right: (box['right'] as num).toDouble(),
                  bottom: (box['bottom'] as num).toDouble(),
                ),
        );
        expect(
          build,
          probe['refused'] as bool ? throwsArgumentError : returnsNormally,
          reason: '${probe['name']}: Google answered ${probe['status']}',
        );
      }
    });

    test('strokes', () {
      final answers = {
        for (final probe
            in (probes['strokes'] as List).cast<Map<String, dynamic>>())
          probe['name'] as String: probe,
      };
      StrokeSelection build(Map<String, dynamic> probe) => StrokeSelection(
        positiveStrokes: [
          for (final dynamic stroke in probe['positive_strokes'])
            MaskTrackerStroke(points(stroke)),
        ],
        negativeStrokes: [
          for (final dynamic stroke in probe['negative_strokes'])
            MaskTrackerStroke(points(stroke)),
        ],
      );
      // Google refuses strokes without a point, and so does the package.
      expect(answers['strokes without a point']!['refused'], isTrue);
      expect(
        () => build(answers['strokes without a point']!),
        throwsArgumentError,
      );
      // Google's EdgeTAM model refuses negative strokes alone. That is the
      // model's rule, not the API's, so the package passes them on.
      expect(answers['negative strokes only']!['refused'], isTrue);
      expect(() => build(answers['negative strokes only']!), returnsNormally);
      expect(answers['a one-point positive stroke']!['refused'], isFalse);
      expect(
        () => build(answers['a one-point positive stroke']!),
        returnsNormally,
      );
    });

    test('timestamps', () async {
      final answers = {
        for (final probe
            in (probes['timestamps'] as List).cast<Map<String, dynamic>>())
          probe['name'] as String: probe['refused'] as bool,
      };
      final tracker = MaskTracker.onBackend(_Backend(), Delegate.cpu);
      Future<bool> refused(int timestamp) async {
        try {
          await tracker.trackForVideo(_frame, timestampMilliseconds: timestamp);
          return false;
        } on ArgumentError {
          return true;
        }
      }

      expect(await refused(10), answers['a first frame at 10']);
      expect(await refused(10), answers['the same timestamp again']);
      expect(await refused(5), answers['an earlier timestamp']);
      expect(
        await refused(20),
        answers['a later timestamp after the two refusals'],
      );
      await tracker.reset();
      expect(await refused(0), answers['timestamp 0 after a reset']);
      expect(answers.values.where((refused) => refused), hasLength(2));
    });
  });

  test('create refuses a delegate the capability query rules out', () async {
    var opened = false;
    maskTrackerBackendFactory = (_) async {
      opened = true;
      return _Backend();
    };
    final capabilities = await queryMaskTrackerCapabilities();
    expect(capabilities.supportedDelegates, isNot(contains(Delegate.gpu)));
    await expectLater(
      MaskTracker.create(
        MaskTrackerOptions(modelBytes: _model, delegate: Delegate.gpu),
      ),
      throwsA(
        isA<RuntimeUnavailableException>().having(
          (error) => error.fix,
          'fix',
          capabilities.unavailableReasons[Delegate.gpu],
        ),
      ),
    );
    expect(opened, isFalse);
  });

  test('every option reaches its field of the C options', () {
    using((arena) {
      final native = arena<mp.MpMaskTrackerOptions>();
      fillMaskTrackerOptions(
        arena,
        native.ref,
        MaskTrackerOptions(
          modelBytes: _model,
          maskType: MaskTrackerMaskType.categoryMask,
          maskColors: [MaskColor(.1, .2, .3, .4), MaskColor(.5, .6, .7, .8)],
          enableRoiTracking: false,
        ),
      );
      final options = native.ref;
      expect(options.running_mode, mp.MpRunningMode.MP_RUNNING_MODE_VIDEO);
      expect(
        options.mask_type,
        mp.MpMaskTrackerMaskType.MP_MASK_TRACKER_MASK_TYPE_CATEGORY_MASK,
      );
      expect(options.mask_colors_count, 2);
      expect(
        [
          for (var i = 0; i < 2; i++) ...[
            options.mask_colors[i].r,
            options.mask_colors[i].g,
            options.mask_colors[i].b,
            options.mask_colors[i].a,
          ],
        ],
        [
          for (final value in [.1, .2, .3, .4, .5, .6, .7, .8])
            closeTo(value, 1e-6),
        ],
      );
      expect(options.enable_roi_tracking, isFalse);
      expect(options.cache_dir, nullptr);
      expect(options.result_callback, nullptr);
      expect(options.result_callback_user_data, nullptr);
      expect(options.base_options.delegate, mp.MpDelegate.MP_DELEGATE_CPU);
      expect(options.base_options.model_asset_buffer_count, _model.length);
    });
  });

  // Google's C struct has no defaults and its zero values are not Google's:
  // no masks, no region-of-interest tracking and an invalid running mode
  // (mask_tracker.h, MediaPipe 1.5.0). The defaults are those of its Python
  // and JavaScript APIs, which tool/official_defaults quotes and checks.
  test("the C options' defaults are Google's, not the struct's zeros", () {
    using((arena) {
      final native = arena<mp.MpMaskTrackerOptions>();
      fillMaskTrackerOptions(
        arena,
        native.ref,
        MaskTrackerOptions(modelBytes: _model),
      );
      final options = native.ref;
      expect(options.running_mode, mp.MpRunningMode.MP_RUNNING_MODE_VIDEO);
      expect(
        options.mask_type,
        mp.MpMaskTrackerMaskType.MP_MASK_TRACKER_MASK_TYPE_OBJECT_MASKS,
      );
      expect(options.enable_roi_tracking, isTrue);
      expect(options.mask_colors, nullptr);
      expect(options.mask_colors_count, 0);
    });
  });

  test('selections reach the C structs, the box in its C field order', () {
    using((arena) {
      final native = nativeObjectSelection(
        arena,
        ObjectSelection(
          positivePoints: [_point(.11, .12), _point(.13, .14)],
          negativePoints: [_point(.21, .22)],
          box: const RectF(left: .31, top: .32, right: .33, bottom: .34),
        ),
      );
      final selection = native.ref;
      expect(selection.positive_points_count, 2);
      expect(selection.positive_points[0].x, closeTo(.11, 1e-6));
      expect(selection.positive_points[0].y, closeTo(.12, 1e-6));
      expect(selection.positive_points[1].x, closeTo(.13, 1e-6));
      expect(selection.positive_points[1].y, closeTo(.14, 1e-6));
      expect(selection.positive_points[1].label, nullptr);
      expect(selection.positive_points[1].has_score, isFalse);
      expect(selection.negative_points_count, 1);
      expect(selection.negative_points[0].x, closeTo(.21, 1e-6));
      expect(selection.negative_points[0].y, closeTo(.22, 1e-6));
      expect(selection.has_box, isTrue);
      // MpRectF is left, top, bottom, right, and the box follows the bool
      // at byte 32 of the 48-byte selection (tool/abi_check.cc has the
      // sizes).
      expect(sizeOf<mp.MpMaskTrackerObjectSelection>(), 48);
      final bytes = ByteData.sublistView(native.cast<Uint8>().asTypedList(48));
      expect(
        [for (var i = 0; i < 4; i++) bytes.getFloat32(32 + i * 4, Endian.host)],
        [
          for (final value in [.31, .32, .34, .33]) closeTo(value, 1e-6),
        ],
      );

      final pointsOnly = nativeObjectSelection(
        arena,
        ObjectSelection(positivePoints: [_point(.5, .5)]),
      ).ref;
      expect(pointsOnly.has_box, isFalse);
      expect(pointsOnly.negative_points, nullptr);
      expect(pointsOnly.negative_points_count, 0);

      final strokes = nativeStrokeSelection(
        arena,
        StrokeSelection(
          positiveStrokes: [
            MaskTrackerStroke([_point(.41, .42), _point(.43, .44)]),
            MaskTrackerStroke(const []),
          ],
          negativeStrokes: [
            MaskTrackerStroke([_point(.51, .52)]),
          ],
        ),
      ).ref;
      expect(strokes.positive_strokes_count, 2);
      expect(strokes.positive_strokes[0].points_count, 2);
      expect(strokes.positive_strokes[0].points[1].x, closeTo(.43, 1e-6));
      expect(strokes.positive_strokes[0].points[1].y, closeTo(.44, 1e-6));
      expect(strokes.positive_strokes[1].points_count, 0);
      expect(strokes.positive_strokes[1].points, nullptr);
      expect(strokes.negative_strokes_count, 1);
      expect(strokes.negative_strokes[0].points[0].x, closeTo(.51, 1e-6));
      expect(strokes.negative_strokes[0].points[0].y, closeTo(.52, 1e-6));
      final positiveOnly = nativeStrokeSelection(
        arena,
        StrokeSelection(
          positiveStrokes: [
            MaskTrackerStroke([_point(.5, .5)]),
          ],
        ),
      ).ref;
      expect(positiveOnly.negative_strokes, nullptr);
      expect(positiveOnly.negative_strokes_count, 0);
    });
  });

  group("the copy of Google's result", () {
    // An image of Google's, 5 by 3 so that its rows are not a multiple of
    // any alignment, each pixel's bytes telling its position and channel.
    const width = 5, height = 3;
    Uint8List pixels(int channels, int seed) => Uint8List.fromList([
      for (var i = 0; i < width * height; i++)
        for (var c = 0; c < channels; c++) (seed + i * 7 + c * 61) % 256,
    ]);

    mp.MpImagePtr image(Arena arena, Uint8List data, mp.MpImageFormat format) {
      final native = arena<Uint8>(data.length)
        ..asTypedList(data.length).setAll(0, data);
      final out = arena<mp.MpImagePtr>();
      checkVisionCall(
        (error) => mp.MpImageCreateFromUint8Data(
          format,
          width,
          height,
          native,
          data.length,
          out,
          error,
        ),
      );
      arena.using(out.value, mp.MpImageFree);
      // Google pads these rows (to 32 bytes for five RGBA pixels on Linux
      // x64), and its accessor still returns them packed: without padding
      // here the copies below would prove nothing about padded rows.
      expect(
        mp.MpImageGetWidthStep(out.value),
        greaterThan(width * mp.MpImageGetChannels(out.value)),
      );
      return out.value;
    }

    /// A result of two objects, written field by field, with [masks].
    Pointer<mp.MpMaskTrackerResult> result(
      Arena arena,
      List<mp.MpImagePtr> masks,
    ) {
      final native = arena<mp.MpMaskTrackerResult>();
      final objects = arena<mp.MpMaskTrackerTrackedObject>(2);
      objects[0]
        ..id = 7
        ..score = 12.5
        ..iou_prediction = .75;
      objects[0].bounding_box
        ..left = .125
        ..top = .25
        ..right = .5
        ..bottom = .625;
      objects[1]
        ..id = -3
        ..score = -4.25
        ..iou_prediction = .0625;
      final list = arena<mp.MpImagePtr>(masks.length);
      for (var i = 0; i < masks.length; i++) {
        list[i] = masks[i];
      }
      native.ref
        ..objects = objects
        ..objects_count = 2
        ..masks = list
        ..masks_count = masks.length
        ..timestamp_ms = 1234567890123;
      return native;
    }

    test('keeps every object and the red channel of its mask', () {
      using((arena) {
        final first = pixels(4, 3), second = pixels(4, 101);
        final copy = copyMaskTrackerResult(
          arena,
          result(arena, [
            image(arena, first, mp.MpImageFormat.kMpImageFormatSrgba),
            image(arena, second, mp.MpImageFormat.kMpImageFormatSrgba),
          ]).ref,
          maskType: MaskTrackerMaskType.objectMasks,
          imageWidth: 640,
          imageHeight: 480,
        );
        expect(copy.imageWidth, 640);
        expect(copy.imageHeight, 480);
        expect(copy.timestampMilliseconds, 1234567890123);
        expect(copy.categoryMask, isNull);
        expect(copy.objects, hasLength(2));
        final tracked = copy.objects[0], lost = copy.objects[1];
        expect(tracked.id, 7);
        expect(tracked.score, 12.5);
        expect(tracked.iouPrediction, .75);
        expect(
          tracked.boundingBox,
          const RectF(left: .125, top: .25, right: .5, bottom: .625),
        );
        expect(lost.id, -3);
        expect(lost.score, -4.25);
        expect(lost.iouPrediction, .0625);
        expect(
          lost.boundingBox,
          const RectF(left: 0, top: 0, right: 0, bottom: 0),
        );
        for (final (object, source) in [(tracked, first), (lost, second)]) {
          expect(object.mask!.width, width);
          expect(object.mask!.height, height);
          expect(object.mask!.values, [
            for (var i = 0; i < width * height; i++) source[i * 4],
          ]);
        }
      });
    });

    test('keeps the color-coded image whole, and nothing without masks', () {
      using((arena) {
        final colors = pixels(4, 17);
        final copy = copyMaskTrackerResult(
          arena,
          result(arena, [
            image(arena, colors, mp.MpImageFormat.kMpImageFormatSrgba),
          ]).ref,
          maskType: MaskTrackerMaskType.categoryMask,
          imageWidth: width,
          imageHeight: height,
        );
        expect(copy.categoryMask!.width, width);
        expect(copy.categoryMask!.height, height);
        expect(copy.categoryMask!.rgba, colors);
        expect(copy.objects.map((object) => object.mask), [null, null]);
        // While no object is tracked Google returns no image.
        final empty = copyMaskTrackerResult(
          arena,
          result(arena, []).ref,
          maskType: MaskTrackerMaskType.categoryMask,
          imageWidth: width,
          imageHeight: height,
        );
        expect(empty.categoryMask, isNull);
        final none = copyMaskTrackerResult(
          arena,
          result(arena, []).ref,
          maskType: MaskTrackerMaskType.none,
          imageWidth: width,
          imageHeight: height,
        );
        expect(none.categoryMask, isNull);
        expect(none.objects.map((object) => object.id), [7, -3]);
        expect(none.objects.map((object) => object.mask), [null, null]);
      });
    });

    test('refuses masks that are not what the header promises', () {
      using((arena) {
        final rgba = image(
          arena,
          pixels(4, 3),
          mp.MpImageFormat.kMpImageFormatSrgba,
        );
        // One mask for two objects.
        expect(
          () => copyMaskTrackerResult(
            arena,
            result(arena, [rgba]).ref,
            maskType: MaskTrackerMaskType.objectMasks,
            imageWidth: width,
            imageHeight: height,
          ),
          throwsA(isA<TaskException>()),
        );
        // A three-channel image where 8-bit RGBA is documented.
        final rgb = image(
          arena,
          pixels(3, 3),
          mp.MpImageFormat.kMpImageFormatSrgb,
        );
        expect(
          () => copyMaskTrackerResult(
            arena,
            result(arena, [rgba, rgb]).ref,
            maskType: MaskTrackerMaskType.objectMasks,
            imageWidth: width,
            imageHeight: height,
          ),
          throwsA(
            isA<TaskException>().having(
              (error) => error.message,
              'message',
              contains('3 channel(s)'),
            ),
          ),
        );
        // A null mask, which would otherwise crash in Google's accessors.
        expect(
          () => copyMaskTrackerResult(
            arena,
            result(arena, [rgba, nullptr]).ref,
            maskType: MaskTrackerMaskType.objectMasks,
            imageWidth: width,
            imageHeight: height,
          ),
          throwsA(
            isA<TaskException>().having(
              (error) => error.message,
              'message',
              contains('mask is missing'),
            ),
          ),
        );
        // A count of masks and no array.
        final noArray = result(arena, [rgba, rgba]);
        noArray.ref.masks = nullptr;
        expect(
          () => copyMaskTrackerResult(
            arena,
            noArray.ref,
            maskType: MaskTrackerMaskType.objectMasks,
            imageWidth: width,
            imageHeight: height,
          ),
          throwsA(
            isA<TaskException>().having(
              (error) => error.message,
              'message',
              contains('masks are missing'),
            ),
          ),
        );
        // A count of objects and no array.
        final noObjects = result(arena, [rgba, rgba]);
        noObjects.ref.objects = nullptr;
        expect(
          () => copyMaskTrackerResult(
            arena,
            noObjects.ref,
            maskType: MaskTrackerMaskType.objectMasks,
            imageWidth: width,
            imageHeight: height,
          ),
          throwsA(
            isA<TaskException>().having(
              (error) => error.message,
              'message',
              contains('objects are missing'),
            ),
          ),
        );
      });
    });
  });
}
