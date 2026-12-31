import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:mediapipe_core/platform_interface.dart';
import 'package:meta/meta.dart';

import '../capabilities.dart';
import '../runner/checks.dart';
import '../runner/native_tasks.dart';
import '../types/mask_tracker_types.dart';
import '../types/options.dart';
import '../types/results.dart';
import '../types/vision_types.dart';
import '../vision_task_backend.dart';

/// Google's Mask Tracker: choose objects in a video with points, a box or
/// strokes, then follow each one's mask from frame to frame.
///
/// Google's vision library serves it on a worker isolate. The capability
/// query, [queryMaskTrackerCapabilities], says where: on the CPU on Linux and
/// macOS. This package has not tested it on Android, iOS, Windows or any
/// GPU, and does not load Google's browser runtime for it, so it does not
/// offer it there yet.
///
/// ```dart
/// final tracker = await MaskTracker.create(
///   MaskTrackerOptions(model: VisionModels.maskTracker),
/// );
/// await tracker.addObject(
///   1,
///   ObjectSelection(
///     positivePoints: [const NormalizedKeypoint(x: 0.5, y: 0.4)],
///   ),
/// );
/// final result = await tracker.trackForVideo(
///   VisionImage.fromFile('frame0.jpg'),
///   timestampMilliseconds: 0,
/// );
/// print(result.objects.single.boundingBox);
/// await tracker.dispose();
/// ```
/// Calls run one at a time, in call order, including calls queued before an
/// earlier one completes: an object added, updated or removed takes effect
/// with the next frame tracked after it. A `Future` cannot cancel native
/// work; `dispose()` waits for work already accepted and is idempotent.
final class MaskTracker implements VisionTask {
  MaskTracker._(this._backend, this.delegate)
    : _checks = VisionTaskChecks('MaskTracker', RunningMode.video);
  final MaskTrackerBackend _backend;
  final VisionTaskChecks _checks;
  Future<void>? _disposing;

  @override
  final Delegate delegate;

  /// Always [RunningMode.video]: the task follows objects through the frames
  /// of one clip. Google's live stream mode is not offered yet.
  @override
  RunningMode get runningMode => RunningMode.video;

  /// Resolves the model and opens Google's task off the calling isolate,
  /// after the capability query admits the delegate here.
  static Future<MaskTracker> create(MaskTrackerOptions options) async {
    requireDelegate(await queryMaskTrackerCapabilities(), options.delegate);
    await resolveTaskModel(options);
    final backend = maskTrackerBackendFactory != null
        ? await maskTrackerBackendFactory!(options)
        : await openNativeMaskTracker(options);
    return MaskTracker._(backend, options.delegate);
  }

  /// Starts tracking a new object under [id], which no tracked object may
  /// have, from the next frame.
  Future<void> addObject(int id, ObjectSelection selection) async {
    _open(id);
    return _backend.addObject(id, selection);
  }

  /// Starts tracking a new object under [id] from the next frame, chosen
  /// with strokes; see [StrokeSelection] for how a model without stroke
  /// inputs reads them.
  Future<void> addObjectFromStrokes(int id, StrokeSelection strokes) async {
    _open(id);
    return _backend.addObjectFromStrokes(id, strokes);
  }

  /// Restarts the tracked object [id] from a new selection, from the next
  /// frame. The object keeps its id and its place in the results. Fails with
  /// a [TaskException] when no object has that id.
  Future<void> updateObject(int id, ObjectSelection selection) async {
    _open(id);
    return _backend.updateObject(id, selection);
  }

  /// As [updateObject], with strokes. A model with stroke inputs
  /// ([supportsStrokes]) refines the object's latest mask instead of
  /// restarting it: pass every stroke of the current gesture, not only its
  /// new part. A model without them restarts the object from points sampled
  /// along the positive strokes.
  Future<void> updateObjectFromStrokes(int id, StrokeSelection strokes) async {
    _open(id);
    return _backend.updateObjectFromStrokes(id, strokes);
  }

  /// Stops tracking the object [id].
  Future<void> removeObject(int id) async {
    _open(id);
    return _backend.removeObject(id);
  }

  /// Stops tracking every object and forgets the clip, so the next frame may
  /// have any timestamp, 0 included. The package forgets the last timestamp
  /// when this is called, to keep calls in order; should Google's reset then
  /// fail, Google still refuses a timestamp that does not increase.
  Future<void> reset() async {
    _checks.open();
    _checks.restartTimestamps();
    return _backend.reset();
  }

  /// Whether the model has stroke inputs, so that strokes are used as drawn.
  /// Google's EdgeTAM models have none.
  Future<bool> supportsStrokes() async {
    _checks.open();
    return _backend.supportsStrokes();
  }

  /// Tracks the objects in the next frame of the clip, whose timestamp in
  /// milliseconds is nonnegative and greater than the frame's before it.
  /// Google's call takes no rotation: pass the frame upright.
  Future<MaskTrackerResult> trackForVideo(
    VisionImage image, {
    required int timestampMilliseconds,
  }) async {
    refuseDeferredImage(image);
    _checks.video(0, timestampMilliseconds);
    return _backend.trackForVideo(image, timestampMilliseconds);
  }

  /// For tests: a tracker on [backend], without the capability query that
  /// [create] asks first.
  @visibleForTesting
  static MaskTracker onBackend(MaskTrackerBackend backend, Delegate delegate) =>
      MaskTracker._(backend, delegate);

  void _open(int id) {
    _checks.open();
    if (id < -0x80000000 || id > 0x7fffffff) {
      throw ArgumentError.value(id, 'id', 'Must fit a C int');
    }
  }

  @override
  Future<void> dispose() {
    _checks.markDisposing();
    return _disposing ??= _backend.dispose();
  }
}
