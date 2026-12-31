import 'package:mediapipe_core/task_worker.dart';

import '../types/mask_tracker_types.dart';
import '../types/options.dart';
import '../types/results.dart';
import '../types/vision_types.dart';
import '../vision_task_backend.dart';
import 'native_mask_tracker.dart';

/// Google's stateful Mask Tracker on a persistent worker isolate: every
/// request travels to the worker in submission order, where Google's vision
/// library keeps the session, so a selection made before a frame is in place
/// when that frame is tracked.
///
/// Not `VisionTaskWorker`: it reopens Google's task when the macOS GPU frame
/// budget is spent, which would drop every tracked object.
final class NativeMaskTrackerRunner implements MaskTrackerBackend {
  NativeMaskTrackerRunner._();

  final _worker = TaskWorker<MaskTrackerRequest, Object?, Never>('MaskTracker');

  /// Loads the task bundle off the calling isolate.
  static Future<NativeMaskTrackerRunner> open(
    MaskTrackerOptions options,
  ) async {
    final runner = NativeMaskTrackerRunner._();
    await runner._worker.start(options, NativeMaskTracker.new);
    return runner;
  }

  @override
  Future<void> addObject(int id, ObjectSelection selection) =>
      _worker.run(SelectObject(id, selection, update: false));

  @override
  Future<void> addObjectFromStrokes(int id, StrokeSelection strokes) =>
      _worker.run(SelectObjectFromStrokes(id, strokes, update: false));

  @override
  Future<void> updateObject(int id, ObjectSelection selection) =>
      _worker.run(SelectObject(id, selection, update: true));

  @override
  Future<void> updateObjectFromStrokes(int id, StrokeSelection strokes) =>
      _worker.run(SelectObjectFromStrokes(id, strokes, update: true));

  @override
  Future<void> removeObject(int id) => _worker.run(RemoveObject(id));

  @override
  Future<void> reset() => _worker.run(const ResetTracker());

  @override
  Future<bool> supportsStrokes() async =>
      (await _worker.run(const QueryStrokeSupport()))! as bool;

  @override
  Future<MaskTrackerResult> trackForVideo(
    VisionImage image,
    int timestampMilliseconds,
  ) async =>
      (await _worker.run(TrackFrame(image, timestampMilliseconds)))!
          as MaskTrackerResult;

  @override
  Future<void> dispose() => _worker.dispose();
}
