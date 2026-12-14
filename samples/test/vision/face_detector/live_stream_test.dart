import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_detector/live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('finds the face in live frames and counts the dropped ones', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(() => findFacesLive(frames(portrait)));
    final faces = lines.where((l) => l.contains(' ms: face at ')).toList();
    expect(faces, isNotEmpty);
    for (final face in faces) {
      expect(numberAfter(face, 'confidence'), greaterThanOrEqualTo(0.7));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    // Every frame is either run or dropped.
    expect(faces.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
