import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:mediapipe_core/platform_interface.dart' show checkCpuNumThreads;
import 'package:test/test.dart';

final class _Options extends TaskOptions {
  _Options({super.cpuNumThreads})
    : super(
        modelPath: 'models/x.task',
        family: 'mediapipe_test',
        registry: const {},
      );
}

void main() {
  group('recommendedCpuNumThreads', () {
    // Processors on the machine -> threads recommended for each profile.
    const table = {
      1: (runtime: 0, small: 1, large: 1),
      2: (runtime: 0, small: 1, large: 1),
      3: (runtime: 0, small: 1, large: 1),
      4: (runtime: 0, small: 2, large: 2),
      6: (runtime: 0, small: 2, large: 3),
      8: (runtime: 0, small: 2, large: 4),
      16: (runtime: 0, small: 2, large: 4),
      128: (runtime: 0, small: 2, large: 4),
    };
    for (final MapEntry(key: processors, value: want) in table.entries) {
      test(
        '$processors processors: half of them, at least 1, at most the cap',
        () {
          expect(
            recommendedCpuNumThreads(
              CpuThreadProfile.runtime,
              processors: processors,
            ),
            want.runtime,
          );
          expect(
            recommendedCpuNumThreads(
              CpuThreadProfile.small,
              processors: processors,
            ),
            want.small,
          );
          expect(
            recommendedCpuNumThreads(
              CpuThreadProfile.large,
              processors: processors,
            ),
            want.large,
          );
        },
      );
    }

    test('no processors reported still gives one thread', () {
      expect(
        recommendedCpuNumThreads(CpuThreadProfile.large, processors: 0),
        1,
      );
    });

    test('the caps are the measured ones', () {
      expect(CpuThreadProfile.runtime.cap, 0);
      expect(CpuThreadProfile.small.cap, 2);
      expect(CpuThreadProfile.large.cap, 4);
    });
  });

  group('cpuNumThreads', () {
    test('null, zero and positive C ints are accepted', () {
      for (final threads in [null, 0, 1, 4, 0x7fffffff]) {
        expect(() => checkCpuNumThreads(threads), returnsNormally);
        expect(_Options(cpuNumThreads: threads).cpuNumThreads, threads);
      }
    });

    test('negative or too large counts throw when the options are made', () {
      for (final threads in [-1, -8, 0x80000000]) {
        expect(() => checkCpuNumThreads(threads), throwsArgumentError);
        expect(() => _Options(cpuNumThreads: threads), throwsArgumentError);
      }
    });

    test('defaults to null, Google\'s runtime default', () {
      expect(_Options().cpuNumThreads, isNull);
    });
  });
}
