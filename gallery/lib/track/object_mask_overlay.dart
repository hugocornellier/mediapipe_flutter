import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:mediapipe_vision/mediapipe_vision.dart' show ObjectMask;

/// The colors the Mask Tracker page gives its objects: one per object it
/// tracks at once. An object takes the first color no other tracked object
/// has, and gives it back when it is removed.
const trackColors = <Color>[
  Color(0xFF43EEB5),
  Color(0xFFFFB300),
  Color(0xFF2196F3),
  Color(0xFFE53935),
  Color(0xFFAB47BC),
  Color(0xFFCDDC39),
  Color(0xFF00BCD4),
  Color(0xFFFF7043),
];

/// The color in [slot] of [trackColors], counted from 0.
Color trackColor(int slot) => trackColors[slot % trackColors.length];

/// How opaque a mask is drawn over the frame, out of 255.
const _maskAlpha = 140;

/// One tracked object's mask and the color to draw it in.
typedef ObjectMaskLayer = ({ObjectMask mask, Color color});

/// How many of [mask]'s pixels lie on the object.
int objectPixels(ObjectMask mask) {
  var count = 0;
  for (final value in mask.values) {
    if (value != 0) count++;
  }
  return count;
}

/// Every layer in one image of [width] by [height] pixels: premultiplied
/// RGBA, as `decodeImageFromPixels` expects, transparent where no object is.
/// Where masks overlap, the later layer shows. A mask of another size is
/// left out: the tracker's masks have the size of their frame.
Uint8List objectMasksRgba(int width, int height, List<ObjectMaskLayer> layers) {
  final rgba = Uint8List(width * height * 4);
  for (final (:mask, :color) in layers) {
    if (mask.width != width || mask.height != height) continue;
    final red = (color.r * _maskAlpha).round();
    final green = (color.g * _maskAlpha).round();
    final blue = (color.b * _maskAlpha).round();
    final values = mask.values;
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final offset = i * 4;
      rgba[offset] = red;
      rgba[offset + 1] = green;
      rgba[offset + 2] = blue;
      rgba[offset + 3] = _maskAlpha;
    }
  }
  return rgba;
}
