/// What Google's Mask Tracker takes and returns: the selections that start
/// or restart an object, and each tracked object's state and masks.
library;

import 'dart:typed_data';

import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:meta/meta.dart';

/// The most points one [ObjectSelection] may hold, a box counting as two, as
/// Google's C API documents for `MpMaskTrackerObjectSelection`.
const maxObjectSelectionPoints = 8;

/// The masks a Mask Tracker returns with each frame, as Google's API names
/// them.
enum MaskTrackerMaskType {
  /// No masks: only each object's score and box.
  none(0),

  /// One binary mask per tracked object, on [TrackedObject.mask].
  objectMasks(1),

  /// One color-coded image of every object, on
  /// `MaskTrackerResult.categoryMask`.
  categoryMask(2);

  const MaskTrackerMaskType(this.nativeValue);

  /// The value Google's C API takes.
  final int nativeValue;
}

/// A rectangle normalized to the input image, from 0 to 1 across its width
/// and height with the origin at the top left: Google's `RectF`, as its C,
/// Python and JavaScript Mask Tracker APIs name the type of a selection's
/// box and of a tracked object's box. Core's `BoundingBox` is in pixels.
@immutable
final class RectF {
  /// Creates a rectangle from its edges; nothing is clamped or ordered.
  const RectF({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  /// Left edge divided by the image width.
  final double left;

  /// Top edge divided by the image height.
  final double top;

  /// Right edge divided by the image width.
  final double right;

  /// Bottom edge divided by the image height.
  final double bottom;

  /// Width as a share of the image's.
  double get width => right - left;

  /// Height as a share of the image's.
  double get height => bottom - top;

  @override
  bool operator ==(Object other) =>
      other is RectF &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() =>
      'RectF(left: $left, top: $top, right: $right, bottom: $bottom)';
}

void _checkPoints(List<NormalizedKeypoint> points) {
  for (final point in points) {
    if (!point.x.isFinite || !point.y.isFinite) {
      throw ArgumentError('Selection coordinates must be finite.');
    }
  }
}

/// The object to track, chosen with points on it, points outside it, a box
/// around it, or any mix of them, in the frame's normalized coordinates.
@immutable
final class ObjectSelection {
  /// Owns unmodifiable copies of the points. Needs at least a point or a
  /// [box], whose left and top edges come before its right and bottom ones,
  /// and at most [maxObjectSelectionPoints] points, a box counting as two.
  /// Google's C API refuses anything else, and accepts points and boxes
  /// that reach outside the frame and a selection of negative points only:
  /// the probes in test/fixtures/mask_tracker/c_api_reference.json record
  /// each, and the tests hold this constructor to them. Only a point's `x`
  /// and `y` are read.
  ObjectSelection({
    List<NormalizedKeypoint> positivePoints = const [],
    List<NormalizedKeypoint> negativePoints = const [],
    this.box,
  }) : positivePoints = List.unmodifiable(positivePoints),
       negativePoints = List.unmodifiable(negativePoints) {
    final count =
        positivePoints.length + negativePoints.length + (box == null ? 0 : 2);
    if (count == 0) {
      throw ArgumentError('Select the object with at least a point or a box.');
    }
    if (count > maxObjectSelectionPoints) {
      throw ArgumentError(
        'A selection holds at most $maxObjectSelectionPoints points, a box '
        'counting as two; this one has $count.',
      );
    }
    _checkPoints(positivePoints);
    _checkPoints(negativePoints);
    if (box case final box?) {
      if (![
        box.left,
        box.top,
        box.right,
        box.bottom,
      ].every((v) => v.isFinite)) {
        throw ArgumentError('Selection coordinates must be finite.');
      }
      if (box.left >= box.right || box.top >= box.bottom) {
        throw ArgumentError(
          'The selection box must have left < right and top < bottom.',
        );
      }
    }
  }

  /// Points on the object.
  final List<NormalizedKeypoint> positivePoints;

  /// Points outside the object.
  final List<NormalizedKeypoint> negativePoints;

  /// A box around the object, or null for none.
  final RectF? box;

  @override
  String toString() =>
      'ObjectSelection(${positivePoints.length} positive, '
      '${negativePoints.length} negative${box == null ? '' : ', $box'})';
}

/// One stroke drawn on the frame: the line through its points, or a dot for
/// a single point, in the frame's normalized coordinates.
///
/// Named after Google's JavaScript `MaskTrackerStroke`: `Stroke` is the
/// Interactive Segmenter's, which has a brush mode.
@immutable
final class MaskTrackerStroke {
  /// Owns an unmodifiable copy of [points]. Google ignores a stroke without
  /// points. Only a point's `x` and `y` are read.
  MaskTrackerStroke(List<NormalizedKeypoint> points)
    : points = List.unmodifiable(points) {
    _checkPoints(points);
  }

  /// The stroke's points, in drawing order.
  final List<NormalizedKeypoint> points;

  @override
  String toString() => 'MaskTrackerStroke(${points.length} points)';
}

/// The object to track, chosen with strokes on it and strokes on the
/// background.
///
/// Only a model with stroke inputs reads the strokes as drawn
/// (`MaskTracker.supportsStrokes`). Google's EdgeTAM models have none: the
/// runtime samples up to [maxObjectSelectionPoints] points along the positive
/// strokes instead, so a stroke can select a part of an object, negative
/// strokes do nothing and a selection without a positive stroke is refused.
@immutable
final class StrokeSelection {
  /// Owns unmodifiable copies of the lists. At least one stroke must have a
  /// point.
  StrokeSelection({
    List<MaskTrackerStroke> positiveStrokes = const [],
    List<MaskTrackerStroke> negativeStrokes = const [],
  }) : positiveStrokes = List.unmodifiable(positiveStrokes),
       negativeStrokes = List.unmodifiable(negativeStrokes) {
    if (![
      ...positiveStrokes,
      ...negativeStrokes,
    ].any((stroke) => stroke.points.isNotEmpty)) {
      throw ArgumentError('Supply at least one stroke with a point.');
    }
  }

  /// Strokes that lie on the object.
  final List<MaskTrackerStroke> positiveStrokes;

  /// Strokes that lie on the background.
  final List<MaskTrackerStroke> negativeStrokes;

  @override
  String toString() =>
      'StrokeSelection(${positiveStrokes.length} positive, '
      '${negativeStrokes.length} negative)';
}

/// A color of the Mask Tracker's color-coded mask: red, green, blue and
/// alpha, each from 0 to 1.
@immutable
final class MaskColor {
  /// Requires finite components in `[0, 1]`.
  MaskColor(this.red, this.green, this.blue, [this.alpha = 1]) {
    for (final value in [red, green, blue, alpha]) {
      if (!value.isFinite || value < 0 || value > 1) {
        throw ArgumentError.value(
          value,
          'color',
          'Must be finite and in [0, 1]',
        );
      }
    }
  }

  /// Red, from 0 to 1.
  final double red;

  /// Green, from 0 to 1.
  final double green;

  /// Blue, from 0 to 1.
  final double blue;

  /// Opacity, from 0 to 1.
  final double alpha;

  @override
  bool operator ==(Object other) =>
      other is MaskColor &&
      other.red == red &&
      other.green == green &&
      other.blue == blue &&
      other.alpha == alpha;

  @override
  int get hashCode => Object.hash(red, green, blue, alpha);

  @override
  String toString() => 'MaskColor($red, $green, $blue, $alpha)';
}

/// One tracked object's binary mask in row-major coordinates: 255 where the
/// object is and 0 elsewhere, owned by the result and valid after the task is
/// disposed.
@immutable
final class ObjectMask {
  /// Owns an unmodifiable copy of [values], [width] times [height] bytes.
  ObjectMask({
    required int width,
    required int height,
    required Uint8List values,
  }) : this.owning(
         width: width,
         height: height,
         values: Uint8List.fromList(values),
       );

  /// Takes [values] as they are, without a copy: for the runtime, which has
  /// just made the buffer and keeps no other reference to it.
  ObjectMask.owning({
    required this.width,
    required this.height,
    required Uint8List values,
  }) : values = values.asUnmodifiableView() {
    if (width <= 0 || height <= 0 || values.length != width * height) {
      throw ArgumentError('Mask dimensions must match the value buffer.');
    }
  }

  /// Mask width in pixels.
  final int width;

  /// Mask height in pixels.
  final int height;

  /// 255 or 0 per pixel, indexed by `y * width + x`.
  final Uint8List values;

  @override
  String toString() => 'ObjectMask($width x $height)';
}

/// The Mask Tracker's color-coded mask of every object: 8-bit RGBA pixels in
/// row-major order, the background opaque black, owned by the result and
/// valid after the task is disposed.
@immutable
final class ColorMask {
  /// Owns an unmodifiable copy of [rgba], [width] times [height] times four
  /// bytes.
  ColorMask({
    required this.width,
    required this.height,
    required Uint8List rgba,
  }) : rgba = Uint8List.fromList(rgba).asUnmodifiableView() {
    if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
      throw ArgumentError('Mask dimensions must match the pixel buffer.');
    }
  }

  /// Mask width in pixels.
  final int width;

  /// Mask height in pixels.
  final int height;

  /// Red, green, blue and alpha bytes, a pixel at `(y * width + x) * 4`.
  final Uint8List rgba;

  @override
  String toString() => 'ColorMask($width x $height)';
}

/// One tracked object in a frame.
@immutable
final class TrackedObject {
  /// Creates the state of the object added under [id].
  const TrackedObject({
    required this.id,
    required this.score,
    required this.iouPrediction,
    required this.boundingBox,
    this.mask,
  });

  /// The id the object was added with.
  final int id;

  /// The object's score, a logit: higher is better, and negative means the
  /// tracker lost the object in this frame.
  final double score;

  /// The predicted intersection over union of the mask, from 0 to 1.
  final double iouPrediction;

  /// The object's box, normalized to the frame; all zeros while the object
  /// is lost.
  final RectF boundingBox;

  /// The object's mask with [MaskTrackerMaskType.objectMasks], else null;
  /// empty while the object is lost.
  final ObjectMask? mask;

  @override
  bool operator ==(Object other) =>
      other is TrackedObject &&
      other.id == id &&
      other.score == score &&
      other.iouPrediction == iouPrediction &&
      other.boundingBox == boundingBox &&
      identical(other.mask, mask);

  @override
  int get hashCode => Object.hash(id, score, iouPrediction, boundingBox, mask);

  @override
  String toString() =>
      'TrackedObject(id: $id, score: $score, iouPrediction: $iouPrediction, '
      '$boundingBox${mask == null ? '' : ', $mask'})';
}
