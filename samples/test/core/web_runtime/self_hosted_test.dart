import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../../../core/web_runtime/self_hosted.dart';

void main() {
  test('points the web runtime at the app\'s own copy', () {
    useSelfHostedRuntime();
    expect(MediaPipeWebRuntime.baseUrl, 'mediapipe/');
  });
}
