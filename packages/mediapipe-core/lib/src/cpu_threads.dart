/// The CPU thread count an app may ask Google's runtime for.
library;

/// How many CPU threads a task's model gains from, measured on MediaPipe
/// 1.3.0 (Linux and Windows x64 and arm64, macOS arm64; Dec 2026). Only
/// [recommendedCpuNumThreads] reads it: a task sends nothing but the app's
/// own `cpuNumThreads`.
///
/// The measured profile of each task:
/// - [large]: Face Landmarker, Gesture Recognizer, Hand Landmarker,
///   Holistic Landmarker, Image Classifier, Object Detector, Pose Landmarker
///   and Text Embedder.
/// - [small]: Audio Classifier, Face Detector, Image Embedder and Text
///   Classifier.
/// - [runtime]: every other task.
enum CpuThreadProfile {
  /// Leave the count to Google's runtime (0). For tasks that gain nothing
  /// from more threads (Image Segmenter, Decision Maker), tasks whose tiny
  /// model gets slower with any (Language Detector), and tasks Google's
  /// runtime already runs on several threads (Interactive Segmenter, where
  /// one thread is 58-111% slower). Also for tasks not measured yet.
  runtime(0),

  /// Small models whose gain stops at two threads and that get slower with
  /// more: Text Classifier (8 threads on 4 cores made it 15-20x slower),
  /// Audio Classifier, Face Detector and Image Embedder.
  small(2),

  /// Vision and embedding models that gain up to four threads: 40-68%
  /// faster than one thread on 4-core machines.
  large(4);

  const CpuThreadProfile(this.cap);

  /// The most threads the recommendation asks for; 0 leaves it to Google.
  final int cap;
}

/// Requires a null, zero or positive thread count that fits a C int.
void checkCpuNumThreads(int? threads) {
  if (threads != null && (threads < 0 || threads > 0x7fffffff)) {
    throw ArgumentError.value(
      threads,
      'cpuNumThreads',
      'Must be null, 0 or a positive C int',
    );
  }
}

/// A `cpuNumThreads` measured to run a task with [profile] faster than
/// Google's runtime default on desktops: half the [processors] (the
/// physical cores on most machines, and room for the app's own threads and
/// a second task), at least 1 and at most the [profile]'s cap; 0, Google's
/// default, for [CpuThreadProfile.runtime]. Opt in per task, for example
/// `HandLandmarkerOptions(cpuNumThreads: recommendedCpuNumThreads(
/// CpuThreadProfile.large, processors: Platform.numberOfProcessors), ...)`.
int recommendedCpuNumThreads(
  CpuThreadProfile profile, {
  required int processors,
}) {
  if (profile.cap == 0) return 0;
  final half = processors ~/ 2;
  return half < 1 ? 1 : (half > profile.cap ? profile.cap : half);
}
