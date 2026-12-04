import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:mediapipe_core/platform_interface.dart'
    show
        CpuThreadProfile,
        checkCpuNumThreads,
        defaultCpuNumThreads,
        runtimePicksCpuThreads;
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
  group('defaultCpuNumThreads', () {
    // Processors on a macOS, Linux or Windows machine -> threads sent for
    // each profile. Large models round half the processors up, small ones
    // down.
    const desktop = {
      0: (runtime: 0, small: 1, large: 1),
      1: (runtime: 0, small: 1, large: 1),
      2: (runtime: 0, small: 1, large: 1),
      3: (runtime: 0, small: 1, large: 2),
      4: (runtime: 0, small: 2, large: 2),
      5: (runtime: 0, small: 2, large: 3),
      6: (runtime: 0, small: 2, large: 3),
      7: (runtime: 0, small: 2, large: 4),
      8: (runtime: 0, small: 2, large: 4),
      16: (runtime: 0, small: 2, large: 4),
      128: (runtime: 0, small: 2, large: 4),
    };
    for (final system in ['macos', 'linux', 'windows']) {
      for (final MapEntry(key: processors, value: want) in desktop.entries) {
        test('$system, $processors processors: half of them, '
            'at least 1, at most the cap', () {
          int threads(CpuThreadProfile profile) => defaultCpuNumThreads(
            profile,
            processors: processors,
            operatingSystem: system,
          );
          expect(threads(CpuThreadProfile.runtime), want.runtime);
          expect(threads(CpuThreadProfile.small), want.small);
          expect(threads(CpuThreadProfile.large), want.large);
        });
      }
    }

    test('Android and iOS send 0, so Google\'s runtime picks the count', () {
      for (final system in ['android', 'ios']) {
        for (final profile in CpuThreadProfile.values) {
          for (final processors in [1, 2, 3, 4, 8, 9, 16]) {
            expect(
              defaultCpuNumThreads(
                profile,
                processors: processors,
                operatingSystem: system,
              ),
              0,
              reason: '$system $profile $processors',
            );
          }
        }
      }
      expect(runtimePicksCpuThreads, {'android', 'ios'});
    });

    test('an app value is passed as is, on every system and profile', () {
      for (final system in ['android', 'ios', 'macos', 'linux', 'windows']) {
        for (final profile in CpuThreadProfile.values) {
          for (final requested in [-1, 0, 1, 3, 64]) {
            expect(
              defaultCpuNumThreads(
                profile,
                processors: 8,
                operatingSystem: system,
                requested: requested,
              ),
              requested,
            );
          }
        }
      }
    });

    test('the caps are the measured ones', () {
      expect(CpuThreadProfile.runtime.cap, 0);
      expect(CpuThreadProfile.small.cap, 2);
      expect(CpuThreadProfile.large.cap, 4);
    });
  });

  group('cpuNumThreads', () {
    test('null, -1, zero and positive C ints are accepted', () {
      for (final threads in [null, -1, 0, 1, 4, 0x7fffffff]) {
        expect(() => checkCpuNumThreads(threads), returnsNormally);
        expect(_Options(cpuNumThreads: threads).cpuNumThreads, threads);
      }
    });

    test('counts below -1 or too large throw when the options are made', () {
      for (final threads in [-2, -8, 0x80000000]) {
        expect(() => checkCpuNumThreads(threads), throwsArgumentError);
        expect(() => _Options(cpuNumThreads: threads), throwsArgumentError);
      }
    });

    test('defaults to null, the package policy', () {
      expect(_Options().cpuNumThreads, isNull);
    });
  });
}
