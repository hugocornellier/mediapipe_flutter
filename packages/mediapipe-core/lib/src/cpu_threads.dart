/// The CPU thread count each task asks Google's runtime for by default.
library;

/// How many CPU threads a task's model gains from, measured on MediaPipe
/// 1.3.0 (Linux and Windows x64 and arm64, macOS arm64; Dec 2026). It
/// matters on macOS, Linux and Windows only: on Android and iOS every task
/// leaves the count to Google's runtime (see [defaultCpuNumThreads]).
enum CpuThreadProfile {
  /// Leave the count to Google's runtime (0). For tasks whose runtime
  /// ignores the count (Decision Maker), tasks whose tiny model gets slower
  /// with more threads (Language Detector), and tasks Google's runtime
  /// already runs on several threads (Interactive Segmenter, where one
  /// thread is 12-113% slower). Also for tasks not measured yet.
  runtime(0),

  /// Small models whose gain stops at two threads and that get slower with
  /// more: Text Classifier (4 threads on a 3-core Mac made it 15x slower),
  /// Audio Classifier, Face Detector and Image Embedder. Half the
  /// processors rounded down, so two threads from four processors up.
  small(2),

  /// Vision and embedding models that gain up to four threads: 1.14-1.85x
  /// faster than one thread at two threads, up to 3.1x at four (Image
  /// Segmenter 1.05-1.33x and 1.04-1.52x). Half the processors rounded up,
  /// so a 3-core machine gets two.
  large(4);

  const CpuThreadProfile(this.cap);

  /// The most threads the default asks for; 0 leaves it to Google.
  final int cap;
}

/// The systems where Google's runtime picks the thread count itself when it
/// is sent 0: half the cores, at least 1 and at most 4
/// (`GetCpuDefaultNumThreads()`,
/// `mediapipe/calculators/tensor/inference_calculator_utils.cc:224-234` at
/// MediaPipe v1.3.0). On macOS, Linux and Windows the same function returns
/// 1, so 0 means one thread there.
const runtimePicksCpuThreads = {'android', 'ios'};

/// Requires a null, -1, zero or positive thread count that fits a C int.
/// 0 and -1 both ask for Google's runtime default ("`<= 0` for the runtime
/// default", `mediapipe/tasks/c/core/base_options.h:114-116`; -1 is
/// `kDefaultNumThreads` in `inference_calculator_utils.cc:244-252` at
/// MediaPipe v1.3.0) and measured the same on every system.
void checkCpuNumThreads(int? threads) {
  if (threads != null && (threads < -1 || threads > 0x7fffffff)) {
    throw ArgumentError.value(
      threads,
      'cpuNumThreads',
      'Must be null, -1, 0 or a positive C int',
    );
  }
}

/// The `cpu_num_threads` a task sends Google on [operatingSystem] (a
/// `Platform.operatingSystem` value): [requested] when the app set one;
/// otherwise 0 on Android and iOS ([runtimePicksCpuThreads]), where Google's
/// runtime already uses half the cores, up to 4; and on macOS, Linux and
/// Windows, where Google's runtime would use one thread, half the
/// [processors] (rounded up for [CpuThreadProfile.large], down for
/// [CpuThreadProfile.small]), at least 1 and at most the [profile]'s cap.
/// [CpuThreadProfile.runtime] always sends 0.
int defaultCpuNumThreads(
  CpuThreadProfile profile, {
  required int processors,
  required String operatingSystem,
  int? requested,
}) {
  if (requested != null) return requested;
  if (profile.cap == 0 || runtimePicksCpuThreads.contains(operatingSystem)) {
    return 0;
  }
  final half = profile == CpuThreadProfile.large
      ? (processors + 1) ~/ 2
      : processors ~/ 2;
  return half < 1 ? 1 : (half > profile.cap ? profile.cap : half);
}
