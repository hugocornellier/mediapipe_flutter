import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_gallery/track/object_mask_overlay.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

ObjectMask _mask(List<int> values, {int width = 2, int height = 2}) =>
    ObjectMask(
      width: width,
      height: height,
      values: Uint8List.fromList(values),
    );

void main() {
  test('each slot has a color of its own', () {
    expect(trackColor(0), trackColors.first);
    expect(trackColor(7), trackColors.last);
    expect(trackColors.toSet(), hasLength(trackColors.length));
  });

  test('counts the pixels on the object', () {
    expect(objectPixels(_mask([255, 0, 255, 0])), 2);
    expect(objectPixels(_mask([0, 0, 0, 0])), 0);
  });

  test('paints each mask premultiplied in its color, the later one on top, '
      'and nothing elsewhere', () {
    const red = Color(0xFFFF0000);
    const blue = Color(0xFF0000FF);
    final rgba = objectMasksRgba(2, 2, [
      (mask: _mask([255, 255, 0, 0]), color: red),
      (mask: _mask([0, 255, 255, 0]), color: blue),
    ]);
    // 140 of 255 opaque, so a full channel is 140 once premultiplied.
    expect(rgba.sublist(0, 4), [140, 0, 0, 140]);
    expect(rgba.sublist(4, 8), [0, 0, 140, 140]);
    expect(rgba.sublist(8, 12), [0, 0, 140, 140]);
    expect(rgba.sublist(12, 16), [0, 0, 0, 0]);
  });

  test('leaves out a mask of another size', () {
    final rgba = objectMasksRgba(2, 2, [
      (mask: _mask([255, 255, 255], width: 3, height: 1), color: trackColor(0)),
    ]);
    expect(rgba, everyElement(0));
  });
}
