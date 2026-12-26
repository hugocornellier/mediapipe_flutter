import 'dart:typed_data';

import 'package:mediapipe_vision/mediapipe_vision.dart';

typedef Frame = ({Uint8List rgba, int width, int height, int milliseconds});

Future<void> followObjectInVideo(Stream<Frame> decodedFrames) async {
  final tracker = await MaskTracker.create(
    MaskTrackerOptions(model: VisionModels.maskTracker),
  );
  try {
    // The object under the middle of the first frame, as object 1.
    await tracker.addObject(
      1,
      ObjectSelection(
        positivePoints: [const NormalizedKeypoint(x: 0.5, y: 0.5)],
      ),
    );
    await for (final frame in decodedFrames) {
      final result = await tracker.trackForVideo(
        VisionImage.fromPixels(
          pixels: frame.rgba,
          width: frame.width,
          height: frame.height,
          format: VisionPixelFormat.rgba,
        ),
        timestampMilliseconds: frame.milliseconds,
      );
      final object = result.objects.single;
      // A negative score means the tracker lost the object in this frame.
      final where = object.score > 0 ? object.boundingBox : 'lost';
      print('${frame.milliseconds} ms: $where');
    }
  } finally {
    await tracker.dispose();
  }
}
