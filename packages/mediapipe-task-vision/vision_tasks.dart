/// Every task name accepted by `hooks.user_defines.mediapipe_vision.tasks`.
///
/// Every task runs on Google's MediaPipe vision library, which this
/// package's hook bundles, or in browsers on Google's JavaScript runtime.
const visionTasks = {
  'face_detector',
  'face_landmarker',
  'gesture_recognizer',
  'hand_landmarker',
  'holistic_landmarker',
  'image_classifier',
  'image_embedder',
  'image_segmenter',
  'interactive_segmenter',
  'mask_tracker',
  'object_detector',
  'pose_landmarker',
};

// Every task but Mask Tracker, which this package has tested on Linux and
// macOS only.
const _mobileVisionTasks = {
  'face_detector',
  'face_landmarker',
  'gesture_recognizer',
  'hand_landmarker',
  'holistic_landmarker',
  'image_classifier',
  'image_embedder',
  'image_segmenter',
  'interactive_segmenter',
  'object_detector',
  'pose_landmarker',
};

// Every task but the Interactive Segmenter and Mask Tracker.
const _windowsVisionTasks = {
  'face_detector',
  'face_landmarker',
  'gesture_recognizer',
  'hand_landmarker',
  'holistic_landmarker',
  'image_classifier',
  'image_embedder',
  'image_segmenter',
  'object_detector',
  'pose_landmarker',
};

/// The vision tasks validated on Google's vision library, by build target.
/// The library exports every task; only these have earned a claim there.
const visionRuntimeTasks = <String, Set<String>>{
  'macos/arm64': visionTasks,
  'ios/arm64': _mobileVisionTasks,
  'ios-simulator/arm64': _mobileVisionTasks,
  'linux/x64': visionTasks,
  'linux/arm64': visionTasks,
  'android/arm64': _mobileVisionTasks,
  'android/x64': _mobileVisionTasks,
  // Flutter's release builds include 32-bit ARM, so the hook accepts the
  // tasks of the other Android targets there, though no capability claims
  // them.
  'android/arm': _mobileVisionTasks,
  // Google's Windows libraries export the stateful Interactive Segmenter but
  // run a stroke in about 25 seconds. Mask Tracker has not been tested there.
  'windows/x64': _windowsVisionTasks,
  'windows/arm64': _windowsVisionTasks,
};
