import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:mediapipe_core/platform_interface.dart' show CpuThreadProfile;
import 'package:mediapipe_core/task_worker.dart';

import '../third_party/mediapipe/vision_bindings.dart' as mp;
import '../types/mask_tracker_types.dart';
import '../types/options.dart';
import '../types/results.dart';
import '../types/vision_types.dart';
import 'native_vision_image.dart' show createVisionImage;
import 'native_vision_task.dart' show checkVisionCall, setVisionBaseOptions;

/// One request to a Mask Tracker session's worker isolate.
sealed class MaskTrackerRequest {
  const MaskTrackerRequest();
}

/// Starts ([update] false) or restarts ([update] true) object [id] from a
/// point and box selection.
final class SelectObject extends MaskTrackerRequest {
  /// The selection for object [id].
  const SelectObject(this.id, this.selection, {required this.update});

  /// The object's id.
  final int id;

  /// The points and box that choose it.
  final ObjectSelection selection;

  /// Whether the object is already tracked.
  final bool update;
}

/// Starts ([update] false) or restarts ([update] true) object [id] from
/// strokes.
final class SelectObjectFromStrokes extends MaskTrackerRequest {
  /// The strokes for object [id].
  const SelectObjectFromStrokes(this.id, this.strokes, {required this.update});

  /// The object's id.
  final int id;

  /// The strokes that choose it.
  final StrokeSelection strokes;

  /// Whether the object is already tracked.
  final bool update;
}

/// Stops tracking object [id].
final class RemoveObject extends MaskTrackerRequest {
  /// The removal of object [id].
  const RemoveObject(this.id);

  /// The object's id.
  final int id;
}

/// Stops tracking every object and forgets the clip.
final class ResetTracker extends MaskTrackerRequest {
  /// The reset.
  const ResetTracker();
}

/// Asks whether the model reads strokes as drawn.
final class QueryStrokeSupport extends MaskTrackerRequest {
  /// The query.
  const QueryStrokeSupport();
}

/// Tracks the objects in one video frame.
final class TrackFrame extends MaskTrackerRequest {
  /// The frame and its timestamp in milliseconds.
  const TrackFrame(this.image, this.timestampMilliseconds);

  /// The frame.
  final VisionImage image;

  /// The frame's timestamp.
  final int timestampMilliseconds;
}

/// [options] as Google's C Mask Tracker options, which [NativeMaskTracker]
/// creates the task with; the options test reads each field back.
///
/// Every field Google gives a default is written: the C struct has none, and
/// its zero values are not Google's defaults (no masks, no region-of-interest
/// tracking, an invalid running mode: mask_tracker.h, the comment above
/// `MpMaskTrackerOptions`). The task runs Google's VIDEO mode, so the
/// LIVE_STREAM callback stays null, and no cache directory is set.
void fillMaskTrackerOptions(
  Arena arena,
  mp.MpMaskTrackerOptions native,
  MaskTrackerOptions options,
) {
  setVisionBaseOptions(
    arena,
    native.base_options,
    options,
    threads: CpuThreadProfile.runtime,
  );
  var colors = nullptr.cast<mp.MpMaskTrackerMaskColor>();
  if (options.maskColors.isNotEmpty) {
    colors = arena<mp.MpMaskTrackerMaskColor>(options.maskColors.length);
    for (var i = 0; i < options.maskColors.length; i++) {
      colors[i]
        ..r = options.maskColors[i].red
        ..g = options.maskColors[i].green
        ..b = options.maskColors[i].blue
        ..a = options.maskColors[i].alpha;
    }
  }
  native
    ..running_mode = mp.MpRunningMode.MP_RUNNING_MODE_VIDEO
    ..mask_type = mp.MpMaskTrackerMaskType.fromValue(
      options.maskType.nativeValue,
    )
    ..mask_colors = colors
    ..mask_colors_count = options.maskColors.length
    ..enable_roi_tracking = options.enableRoiTracking
    ..cache_dir = nullptr
    ..result_callback = nullptr
    ..result_callback_user_data = nullptr;
}

/// [selection] as Google's C struct, allocated in [arena]. `MpRectF` lists
/// its fields as left, top, bottom, right, so the box is written by name.
Pointer<mp.MpMaskTrackerObjectSelection> nativeObjectSelection(
  Arena arena,
  ObjectSelection selection,
) {
  final native = arena<mp.MpMaskTrackerObjectSelection>();
  native.ref
    ..positive_points = _nativePoints(arena, selection.positivePoints)
    ..positive_points_count = selection.positivePoints.length
    ..negative_points = _nativePoints(arena, selection.negativePoints)
    ..negative_points_count = selection.negativePoints.length
    ..has_box = selection.box != null;
  if (selection.box case final box?) {
    native.ref.box
      ..left = box.left
      ..top = box.top
      ..right = box.right
      ..bottom = box.bottom;
  }
  return native;
}

/// [selection] as Google's C struct, allocated in [arena].
Pointer<mp.MpMaskTrackerStrokeSelection> nativeStrokeSelection(
  Arena arena,
  StrokeSelection selection,
) {
  final native = arena<mp.MpMaskTrackerStrokeSelection>();
  native.ref
    ..positive_strokes = _nativeStrokes(arena, selection.positiveStrokes)
    ..positive_strokes_count = selection.positiveStrokes.length
    ..negative_strokes = _nativeStrokes(arena, selection.negativeStrokes)
    ..negative_strokes_count = selection.negativeStrokes.length;
  return native;
}

/// Google reads only a point's coordinates; the arena zeroes the rest.
Pointer<mp.MpNormalizedKeypoint> _nativePoints(
  Arena arena,
  List<NormalizedKeypoint> points,
) {
  if (points.isEmpty) return nullptr;
  final native = arena<mp.MpNormalizedKeypoint>(points.length);
  for (var i = 0; i < points.length; i++) {
    native[i]
      ..x = points[i].x
      ..y = points[i].y
      ..label = nullptr
      ..score = 0
      ..has_score = false;
  }
  return native;
}

Pointer<mp.MpMaskTrackerStroke> _nativeStrokes(
  Arena arena,
  List<MaskTrackerStroke> strokes,
) {
  if (strokes.isEmpty) return nullptr;
  final native = arena<mp.MpMaskTrackerStroke>(strokes.length);
  for (var i = 0; i < strokes.length; i++) {
    native[i]
      ..points = _nativePoints(arena, strokes[i].points)
      ..points_count = strokes[i].points.length;
  }
  return native;
}

RectF _rect(mp.MpRectF rect) => RectF(
  left: rect.left,
  top: rect.top,
  right: rect.right,
  bottom: rect.bottom,
);

/// One of Google's 8-bit RGBA result masks: its size and its pixels, still
/// Google's memory, valid until the result is closed.
///
/// Google's accessor hands out the rows without their padding: where the
/// image's rows are padded (`MpImageGetWidthStep` is more than four bytes a
/// pixel) it copies them into a contiguous buffer first, as image.h says and
/// test/mask_tracker_api_test.dart shows on a padded image.
(int width, int height, Uint8List rgba) _maskPixels(
  Arena arena,
  mp.MpImagePtr image,
) {
  if (image == nullptr) {
    throw const TaskException('Native tracker mask is missing.');
  }
  final width = mp.MpImageGetWidth(image);
  final height = mp.MpImageGetHeight(image);
  final channels = mp.MpImageGetChannels(image);
  final depth = mp.MpImageGetByteDepth(image);
  if (width < 1 || height < 1 || channels != 4 || depth != 1) {
    throw TaskException(
      'Native tracker mask has $channels channel(s) of $depth byte(s) at '
      '${width}x$height; expected 8-bit RGBA.',
    );
  }
  final data = arena<Pointer<Uint8>>();
  checkVisionCall((error) => mp.MpImageDataUint8(image, data, error));
  if (data.value == nullptr) {
    throw const TaskException('Native mask data is missing.');
  }
  return (width, height, data.value.asTypedList(width * height * 4));
}

/// Owns everything in one of Google's results before it is closed: each
/// object with its mask ([MaskTrackerMaskType.objectMasks], where Google's
/// `masks[i]` belongs to `objects[i]` and the red channel is the mask), or
/// the color-coded image ([MaskTrackerMaskType.categoryMask], `masks[0]`).
MaskTrackerResult copyMaskTrackerResult(
  Arena arena,
  mp.MpMaskTrackerResult result, {
  required MaskTrackerMaskType maskType,
  required int imageWidth,
  required int imageHeight,
}) {
  final perObject = maskType == MaskTrackerMaskType.objectMasks;
  if (perObject && result.masks_count != result.objects_count) {
    throw TaskException(
      'Native tracker returned ${result.masks_count} masks for '
      '${result.objects_count} objects.',
    );
  }
  if (result.objects_count > 0 && result.objects == nullptr) {
    throw const TaskException('Native tracker objects are missing.');
  }
  if (result.masks_count > 0 && result.masks == nullptr) {
    throw const TaskException('Native tracker masks are missing.');
  }
  ObjectMask objectMask(int index) {
    final (width, height, rgba) = _maskPixels(arena, result.masks[index]);
    final values = Uint8List(width * height);
    for (var i = 0; i < values.length; i++) {
      values[i] = rgba[i * 4];
    }
    return ObjectMask.owning(width: width, height: height, values: values);
  }

  ColorMask? categoryMask;
  if (maskType == MaskTrackerMaskType.categoryMask && result.masks_count > 0) {
    final (width, height, rgba) = _maskPixels(arena, result.masks[0]);
    categoryMask = ColorMask(width: width, height: height, rgba: rgba);
  }
  return MaskTrackerResult(
    objects: [
      for (var i = 0; i < result.objects_count; i++)
        TrackedObject(
          id: result.objects[i].id,
          score: result.objects[i].score,
          iouPrediction: result.objects[i].iou_prediction,
          boundingBox: _rect(result.objects[i].bounding_box),
          mask: perObject ? objectMask(i) : null,
        ),
    ],
    categoryMask: categoryMask,
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    timestampMilliseconds: result.timestamp_ms,
  );
}

/// One Mask Tracker session, owned by its persistent worker isolate: Google's
/// vision library keeps the tracked objects and the clip's memory between
/// requests.
final class NativeMaskTracker
    extends WorkerTask<MaskTrackerRequest, Object?, Never> {
  /// Creates Google's task and acquires its native handle.
  /// `MaskTracker.create` has asked the capability query, which admits only
  /// the CPU on the targets the package has tested.
  NativeMaskTracker(MaskTrackerOptions options) : _maskType = options.maskType {
    using((arena) {
      final native = arena<mp.MpMaskTrackerOptions>();
      fillMaskTrackerOptions(arena, native.ref, options);
      final output = arena<mp.MpMaskTrackerPtr>();
      checkVisionCall((error) => mp.MpMaskTrackerCreate(native, output, error));
      _task = output.value;
    });
  }

  final MaskTrackerMaskType _maskType;
  mp.MpMaskTrackerPtr _task = nullptr;

  /// The worker's requests, each one of Google's calls.
  @override
  Object? run(MaskTrackerRequest input) {
    switch (input) {
      case SelectObject(:final id, :final selection, :final update):
        using((arena) {
          final native = nativeObjectSelection(arena, selection);
          checkVisionCall(
            (error) => update
                ? mp.MpMaskTrackerUpdateObject(_task, id, native, error)
                : mp.MpMaskTrackerAddObject(_task, id, native, error),
          );
        });
        return null;
      case SelectObjectFromStrokes(:final id, :final strokes, :final update):
        using((arena) {
          final native = nativeStrokeSelection(arena, strokes);
          checkVisionCall(
            (error) => update
                ? mp.MpMaskTrackerUpdateObjectFromStrokes(
                    _task,
                    id,
                    native,
                    error,
                  )
                : mp.MpMaskTrackerAddObjectFromStrokes(
                    _task,
                    id,
                    native,
                    error,
                  ),
          );
        });
        return null;
      case RemoveObject(:final id):
        checkVisionCall(
          (error) => mp.MpMaskTrackerRemoveObject(_task, id, error),
        );
        return null;
      case ResetTracker():
        checkVisionCall((error) => mp.MpMaskTrackerReset(_task, error));
        return null;
      case QueryStrokeSupport():
        return using((arena) {
          final supported = arena<Bool>();
          checkVisionCall(
            (error) => mp.MpMaskTrackerSupportsStrokes(_task, supported, error),
          );
          return supported.value;
        });
      case TrackFrame(:final image, :final timestampMilliseconds):
        return track(image, timestampMilliseconds);
    }
  }

  /// Tracks one frame and copies its result before Google's memory is
  /// released. Google's call takes no rotation or region of interest.
  MaskTrackerResult track(VisionImage input, int timestampMilliseconds) =>
      using((arena) {
        final image = createVisionImage(
          arena,
          input,
          expandRgbForGpu: false,
          checked: checkVisionCall,
        );
        try {
          final result = arena<mp.MpMaskTrackerResult>();
          checkVisionCall(
            (error) => mp.MpMaskTrackerTrackForVideo(
              _task,
              image,
              timestampMilliseconds,
              result,
              error,
            ),
          );
          try {
            return copyMaskTrackerResult(
              arena,
              result.ref,
              maskType: _maskType,
              imageWidth: mp.MpImageGetWidth(image),
              imageHeight: mp.MpImageGetHeight(image),
            );
          } finally {
            // This releases the contents, while the arena owns the struct.
            mp.MpMaskTrackerCloseResult(result);
          }
        } finally {
          mp.MpImageFree(image);
        }
      });

  /// Releases the task exactly once.
  @override
  void close() {
    if (_task == nullptr) return;
    final task = _task;
    _task = nullptr;
    checkVisionCall((error) => mp.MpMaskTrackerClose(task, error));
  }
}
