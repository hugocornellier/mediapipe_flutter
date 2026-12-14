import 'package:flutter_test/flutter_test.dart';

import '../../../vision/face_landmarker/expressions_live_stream.dart';
import '../../harness.dart';

void main() {
  setUpSamples();

  test('prints the strongest blendshape of live frames', () async {
    final portrait = await decodeImage(facePhoto);
    final lines = await capturePrints(
      () => readExpressionsLive(frames(portrait)),
    );
    final shapes = lines.where((l) => l.contains(' ms: ')).toList();
    expect(shapes, isNotEmpty);
    for (final line in shapes) {
      expect(line, matches(RegExp(r'^\d+ ms: [a-zA-Z_]+ [01]\.\d\d$')));
    }
    expect(lines.last, matches(RegExp(r'^\d+ frames dropped$')));
    expect(shapes.length + numberAfter(lines.last, '').toInt(), 3);
  });
}
