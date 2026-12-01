import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:yaml/yaml.dart';

import '../../native_assets.dart';

/// The name each task family binds its own MediaPipe library under:
/// `package:mediapipe_vision/mediapipe.dylib`, `package:mediapipe_text/...`
/// and `package:mediapipe_audio/...`.
///
/// Google builds one C library per family, so an app bundles only the
/// families it depends on. The libraries keep their symbols to themselves,
/// so the three load side by side in one process.
const familyRuntimeAssetName = 'mediapipe.dylib';

/// Google's MediaPipe build that names the mirror release holding the
/// libraries: the 1.3.0 release build of December 1, 2026.
const familyRuntimeVersion = '1.3.0';

/// Google's archive of the December 1, 2026 build, where the hooks download
/// Google's libraries: each one is read from it with HTTP range requests,
/// without the rest of the archive.
///
/// `hooks.user_defines.mediapipe_core.asset_source` replaces it for offline
/// and mirrored builds: a directory or URL holding each file under its
/// SHA-256.
const familyRuntimeArchiveUrl =
    'https://storage.googleapis.com/mediapipe-assets/prebuilts/'
    'mediapipe_tasks_c/1.3.0/mediapipe_tasks_c_1.3.0.zip';

/// One of Google's files, exactly as Google ships it.
final class FamilyRuntime {
  /// Pins the file at [path] in Google's archive by digest and size.
  const FamilyRuntime(this.path, this.sha256, this.bytes);

  /// Where the file is in [familyRuntimeArchiveUrl], such as
  /// `vision/darwin_arm64/libmediapipe_tasks_vision.dylib`.
  final String path;

  /// Google's file name: a library, or a framework zip on iOS.
  String get fileName => path.substring(path.lastIndexOf('/') + 1);

  /// SHA-256 of the only accepted bytes.
  final String sha256;

  /// Exact size in bytes.
  final int bytes;

  /// The download: the file in Google's archive. The hook saves it as
  /// [fileName].
  DownloadAsset get asset =>
      DownloadAsset(url: '$familyRuntimeArchiveUrl#$path', sha256: sha256);
}

/// Google's per-family libraries, by family and build target.
///
/// Android has 32-bit ARM too, which Flutter's release builds include, though
/// no task claims it; browsers run Google's JavaScript runtime instead.
///
/// Every file comes from Google's release build of December 1, 2026
/// (MediaPipe 1.3.0), unmodified. iOS has one framework zip for devices and
/// one for the Simulator.
const familyRuntimes = <String, Map<String, FamilyRuntime>>{
  'vision': {
    'macos/arm64': FamilyRuntime(
      'vision/darwin_arm64/libmediapipe_tasks_vision.dylib',
      '75a039342382a6b599b2a61aaac39b86ef0d8c7b4d6773641bdd8fac05a3b753',
      30089136,
    ),
    'android/arm64': FamilyRuntime(
      'vision/android_arm64-v8a/libmediapipe_tasks_vision.so',
      '85623f6242d36a7c1b4eb1d075e081ca36e0c6a509647d1796eeaa3a8d29403f',
      19107280,
    ),
    'android/arm': FamilyRuntime(
      'vision/android_armeabi-v7a/libmediapipe_tasks_vision.so',
      '4a4c5655798a5140c4601910ad2a0b3055ac75257ad58b475ba1e74ed8ead786',
      13749032,
    ),
    'android/x64': FamilyRuntime(
      'vision/android_x86_64/libmediapipe_tasks_vision.so',
      '5d9457c70eda0c8842cd4ce9ef22e0d6bf0ac9f717bbe0fc8ffa2d57a4382ff9',
      23450064,
    ),
    'ios/arm64': FamilyRuntime(
      'vision/ios_arm64/MediaPipeTasksVisionC.framework.zip',
      '9c2982e4e6b2bcfd3b24fbf4c0e44f2e6f40bdc321b525529e1661804f3e5cff',
      9296841,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'vision/ios_simulator/MediaPipeTasksVisionC.framework.zip',
      '320ab01d410d10845733d4427448b318b039c91917b8bc39d6061100f4d68e0a',
      20113248,
    ),
    'linux/x64': FamilyRuntime(
      'vision/linux_x86_64/libmediapipe_tasks_vision.so',
      'dd28b5ae2b639af29b1e83634054045e6d53fe44033fae92d81a0d283150d9fd',
      41175872,
    ),
    'linux/arm64': FamilyRuntime(
      'vision/linux_arm64/libmediapipe_tasks_vision.so',
      '35409f1b3bde83aa8172aba3fbb79da0f68fcf1d00a21c01d441d187cf3c929e',
      37099896,
    ),
    'windows/x64': FamilyRuntime(
      'vision/windows_x86_64/mediapipe_tasks_vision.dll',
      '4b96dcecc3ce8b81ab1a15785c709e319d4ec0c640ddc20fbe88e24b07a674ca',
      29995520,
    ),
    'windows/arm64': FamilyRuntime(
      'vision/windows_arm64/mediapipe_tasks_vision.dll',
      '93e43d211bfd8731859fb3cccff53db2434ba49eecb17b0e41046aa02c92dc10',
      23122432,
    ),
  },
  'text': {
    'macos/arm64': FamilyRuntime(
      'text/darwin_arm64/libmediapipe_tasks_text.dylib',
      '7cd6542a4d3afd40144f0c2785d083243940719bcc679fd9cc76be3160494968',
      28527424,
    ),
    'android/arm64': FamilyRuntime(
      'text/android_arm64-v8a/libmediapipe_tasks_text.so',
      '2229df4ce1b96eae7cd75408ea4caefdd2f2f338c49548cff0c0cbccef87be0b',
      18056592,
    ),
    'android/arm': FamilyRuntime(
      'text/android_armeabi-v7a/libmediapipe_tasks_text.so',
      '0212bd5f79d5acd2d2b4152e948fa2cb65062cfa99ca3cfc03e49f90890f3287',
      12617192,
    ),
    'android/x64': FamilyRuntime(
      'text/android_x86_64/libmediapipe_tasks_text.so',
      '05d2d4e1cf7b69225ddc4035d620fcb11c3e8290b96fbf6048f4bc3bd02c996c',
      21985296,
    ),
    'ios/arm64': FamilyRuntime(
      'text/ios_arm64/MediaPipeTasksTextC.framework.zip',
      '667e7b457024253e80380a3b83bd2f12498b9f83d94550b35a5ecaee97b2b4e1',
      9114291,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'text/ios_simulator/MediaPipeTasksTextC.framework.zip',
      '43b891a3ad7aa228af04a538e5b24536d810347a11f65e6cc95ac66eecb3b882',
      19076168,
    ),
    'linux/x64': FamilyRuntime(
      'text/linux_x86_64/libmediapipe_tasks_text.so',
      '26d3f9e599d017db5784d1a3882454926b5542c6eb7a19f41b62764950ea012c',
      42816880,
    ),
    'linux/arm64': FamilyRuntime(
      'text/linux_arm64/libmediapipe_tasks_text.so',
      '2e70cd731fa6a9b65a06cc79fc9ede9873c42a7728e6dcefda96beca923b06ee',
      39055080,
    ),
    'windows/x64': FamilyRuntime(
      'text/windows_x86_64/mediapipe_tasks_text.dll',
      '332a654004d60118c3d0ae7f45d1edc66eac16f7a8b1666d94db87c1d19aa305',
      31127040,
    ),
    'windows/arm64': FamilyRuntime(
      'text/windows_arm64/mediapipe_tasks_text.dll',
      'b75b9b4b3618e77701efbdf8cd58614ffb0a31c1ee21c28da2bbc3e18c088759',
      24782848,
    ),
  },
  'audio': {
    'macos/arm64': FamilyRuntime(
      'audio/darwin_arm64/libmediapipe_tasks_audio.dylib',
      '21406ebaceda5663e286d5ebbab2ad4d90269a4ee6a7774ccb56962e7237553e',
      27303456,
    ),
    'android/arm64': FamilyRuntime(
      'audio/android_arm64-v8a/libmediapipe_tasks_audio.so',
      '8434038f9d7f7091e3ab18c6a527907d86ed3967f43a6d04f260dc0be4fe74c7',
      17617360,
    ),
    'android/arm': FamilyRuntime(
      'audio/android_armeabi-v7a/libmediapipe_tasks_audio.so',
      '9163093eacef99be71a4f3501187747b6174b25064a5b8f7e98beda8b7c6035f',
      12428776,
    ),
    'android/x64': FamilyRuntime(
      'audio/android_x86_64/libmediapipe_tasks_audio.so',
      '75d0ec42bf820966412ef048a3e854702c9fd79fd18105eca122cd78311be379',
      21603984,
    ),
    'ios/arm64': FamilyRuntime(
      'audio/ios_arm64/MediaPipeTasksAudioC.framework.zip',
      '36af12464b98d4ca146f7693a8e9e3e1c1d9be6fc134a7404c60472efd6894b9',
      9294064,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'audio/ios_simulator/MediaPipeTasksAudioC.framework.zip',
      'e3c605afad14c85762cf99894abaabe74de5a0223843395453940daa77188544',
      19522731,
    ),
    'linux/x64': FamilyRuntime(
      'audio/linux_x86_64/libmediapipe_tasks_audio.so',
      'e04912e2d952805fe7cedf5293d7af9f7822ccc33cf58776ea86afd7984e146c',
      44430832,
    ),
    'linux/arm64': FamilyRuntime(
      'audio/linux_arm64/libmediapipe_tasks_audio.so',
      'fd878dd83b0b6e1c15bcb5e363113d87dcc921705c63df8a9868175e011cc825',
      40526216,
    ),
    'windows/x64': FamilyRuntime(
      'audio/windows_x86_64/mediapipe_tasks_audio.dll',
      '8bfb66e29c96341388a15d33f5a8f82776d886f83b32a192a005ea14045a67ed',
      53525504,
    ),
    'windows/arm64': FamilyRuntime(
      'audio/windows_arm64/mediapipe_tasks_audio.dll',
      '3c8ea3e04fed5522a611a1e29d175e68325bc572bab3ec62fd13538276423e69',
      42881536,
    ),
  },
  'retrieval': {
    'macos/arm64': FamilyRuntime(
      'retrieval/darwin_arm64/libmediapipe_tasks_retrieval.dylib',
      '6ec31844d223af9b4156d1fe27b0799ac2aad5ea1239796bef5c9f0b13e4fe95',
      28059744,
    ),
    'android/arm64': FamilyRuntime(
      'retrieval/android_arm64-v8a/libmediapipe_tasks_retrieval.so',
      'f583aee955d5e6560bfd1bf935b1239a13993db1fcf932954967cbdacf82076d',
      17636752,
    ),
    'android/arm': FamilyRuntime(
      'retrieval/android_armeabi-v7a/libmediapipe_tasks_retrieval.so',
      '979af67b025c057316839d96db0218b94c2e0b5c35744fc35e50496d4e5f06b4',
      12597864,
    ),
    'android/x64': FamilyRuntime(
      'retrieval/android_x86_64/libmediapipe_tasks_retrieval.so',
      '4cb920d7b911047c3d19ffc0e731d32b011c36f896b4ca1d6f966676ef5f8f62',
      21836624,
    ),
    'ios/arm64': FamilyRuntime(
      'retrieval/ios_arm64/MediaPipeTasksRetrievalC.framework.zip',
      '579fe648c0c0539a2516c4fe8d7f7e12db9ac4d9b7c25a5513401c0c3f7a9a13',
      8785178,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'retrieval/ios_simulator/MediaPipeTasksRetrievalC.framework.zip',
      '585fe3984ed640476d16ec00176dee3e625ce275167cc683d854dc6246457d62',
      19062211,
    ),
    'linux/x64': FamilyRuntime(
      'retrieval/linux_x86_64/libmediapipe_tasks_retrieval.so',
      'b67e8175cf31a10d08afe89ce087b743b7411614fd0908c19454d266ce53f908',
      33494384,
    ),
    'linux/arm64': FamilyRuntime(
      'retrieval/linux_arm64/libmediapipe_tasks_retrieval.so',
      '5f9ed4bca739b47fa1c1461403882e2cbaa57fc817d2a8ac27f0b977469daf6b',
      30085016,
    ),
    'windows/x64': FamilyRuntime(
      'retrieval/windows_x86_64/mediapipe_tasks_retrieval.dll',
      '985201d5426a49bb11ee925fc06749b307835ed2fd95b39d7d5226439a9bcc6e',
      27979776,
    ),
    'windows/arm64': FamilyRuntime(
      'retrieval/windows_arm64/mediapipe_tasks_retrieval.dll',
      '09fb5c7e93e3f4f4880f8cd6b9c355ff3f11301d9b01093b9ab52d34f734d7a3',
      21491712,
    ),
  },
  'decision': {
    'macos/arm64': FamilyRuntime(
      'decision/darwin_arm64/libmediapipe_tasks_decision.dylib',
      '226b2457ece5101140d0447ef90d5c6889be6802d5548e8be808de4a850b9e77',
      14132256,
    ),
    'android/arm64': FamilyRuntime(
      'decision/android_arm64-v8a/libmediapipe_tasks_decision.so',
      'c155430aae10e74d47a190a93b6f7e0fe752071e9c04411e70ad3f3ed474c8e7',
      13582032,
    ),
    'android/arm': FamilyRuntime(
      'decision/android_armeabi-v7a/libmediapipe_tasks_decision.so',
      '987020c6ea8f3ca41473007c01871c129efd9c3af76566cedb4d50846ef77477',
      9557160,
    ),
    'android/x64': FamilyRuntime(
      'decision/android_x86_64/libmediapipe_tasks_decision.so',
      '208aab26a1edc2254ae67fc4cd5670e8b9116687419532f582872d85fd488dee',
      17049104,
    ),
    'ios/arm64': FamilyRuntime(
      'decision/ios_arm64/MediaPipeTasksDecisionC.framework.zip',
      '00473cbe41c9012afaf498e647eda97225091918f7ff3cce25e533eeada46734',
      6645628,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'decision/ios_simulator/MediaPipeTasksDecisionC.framework.zip',
      '141dc289b12021d14a2f2634c830618e07878572b4997782af5f6e3665152fd3',
      14402824,
    ),
    'linux/x64': FamilyRuntime(
      'decision/linux_x86_64/libmediapipe_tasks_decision.so',
      '160c490a737e3f225ede220efc5429600e45ef9b92b510b3bc5deeb5bea7b80c',
      38050000,
    ),
    'linux/arm64': FamilyRuntime(
      'decision/linux_arm64/libmediapipe_tasks_decision.so',
      'a0fc6b3ebb49b8656d2f39cdf304fbe8c1f6712c17e3f15e9fb72209d9ab3c40',
      34322368,
    ),
    'windows/x64': FamilyRuntime(
      'decision/windows_x86_64/mediapipe_tasks_decision.dll',
      '159756151ef34513eead0b5ac0f7dafa8da5e0ebe19a7d9c9dbe193b037ed063',
      43898368,
    ),
    'windows/arm64': FamilyRuntime(
      'decision/windows_arm64/mediapipe_tasks_decision.dll',
      '8c5d13d2ed9d0ee903cf81e6e55a74d692fe9f609764d4040077fc986e5d5b4b',
      34905600,
    ),
  },
};

/// [family]'s library for [target], or an [UnsupportedError] naming the
/// targets that have one.
FamilyRuntime requireFamilyRuntime(String family, String target) {
  final runtimes = familyRuntimes[family];
  if (runtimes == null) throw ArgumentError.value(family, 'family');
  final runtime = runtimes[target];
  if (runtime != null) return runtime;
  throw UnsupportedError(_unsupportedTarget(family, target, runtimes.keys));
}

String _unsupportedTarget(
  String family,
  String target,
  Iterable<String> targets,
) => switch (target) {
  // Flutter's macOS release and profile builds include Intel unless the
  // app excludes it; debug builds target only the host.
  'macos/x64' =>
    'mediapipe_$family has no MediaPipe library for Intel Macs '
        "(macos/x64), and Flutter's macOS release and profile builds "
        'include Intel by default. Build the app for Apple Silicon only: add '
        'ARCHS = arm64 and EXCLUDED_ARCHS = x86_64 to '
        'macos/Runner/Configs/AppInfo.xcconfig, or run '
        '`flutter config --enable-macos-arm64-only`.',
  'ios-simulator/x64' =>
    'mediapipe_$family has no MediaPipe library for the Intel iOS '
        'Simulator (ios-simulator/x64). Exclude that slice in the Runner '
        "target's build settings: "
        'EXCLUDED_ARCHS[sdk=iphonesimulator*] = x86_64.',
  _ =>
    'mediapipe_$family has no MediaPipe library for $target. Targets: '
        '${targets.join(', ')}, plus browsers through Google\'s '
        'JavaScript runtime.',
};

/// The lowest Android API level Google's Android libraries load on: they are
/// built for Android 9.
const familyRuntimeMinimumAndroidApi = 28;

/// Bundles [family]'s library for the hook's target under
/// [familyRuntimeAssetName], in the calling family's package: Google's
/// per-family library ([familyRuntimes]).
Future<void> bundleFamilyRuntime(
  BuildInput input,
  BuildOutputBuilder output, {
  required String family,
}) async {
  checkFamilyRelease(input.packageName, input.packageRoot);
  final code = input.config.code;
  requireDynamicLinking(code);
  final target = buildTarget(code);
  final runtime = requireFamilyRuntime(family, target);
  if (code.targetOS == OS.android &&
      code.android.targetNdkApi < familyRuntimeMinimumAndroidApi) {
    throw UnsupportedError(
      "mediapipe_$family runs Google's MediaPipe library, which needs Android "
      '9 (API $familyRuntimeMinimumAndroidApi); this app targets API '
      '${code.android.targetNdkApi}. Set minSdk = '
      '$familyRuntimeMinimumAndroidApi in android/app/build.gradle(.kts).',
    );
  }
  final source = hookAssetSource(input);
  final cache = Directory.fromUri(
    input.outputDirectoryShared.resolve('${runtime.sha256}/'),
  );
  final download = await downloadVerified(
    runtime.asset,
    File.fromUri(cache.uri.resolve(runtime.fileName)),
    source: source,
  );
  if (await download.length() != runtime.bytes) {
    throw StateError('$target $family runtime size mismatch.');
  }
  final library = code.targetOS == OS.iOS
      ? await _extractIosBinary(
          download,
          simulator: code.iOS.targetSdk == IOSSdk.iPhoneSimulator,
        )
      : download;
  output.dependencies.add(download.uri);
  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: familyRuntimeAssetName,
      linkMode: DynamicLoadingBundled(),
      file: library.uri,
    ),
  );
}

/// The oldest release of each task family that reads this core's libraries:
/// 0.6.0 moved to MediaPipe 1.3.0, whose `MpBaseOptions` grew from 80 to 144
/// bytes, so every task's options after it moved by 64.
const _minimumFamilyRelease = (0, 6, 0);

/// Stops the build when [packageRoot] is a pub.dev release of [package]
/// older than [_minimumFamilyRelease], which would pass this core's
/// libraries options laid out for MediaPipe 1.2.3.
///
/// Only hosted releases are checked, where the version names the code. A path
/// or git checkout passes, as does a pubspec without a plain version.
///
/// The error names core's version from the pubspec in [coreRoot], by default
/// where `package:mediapipe_core/` resolves in the running hook.
void checkFamilyRelease(String package, Uri packageRoot, {Uri? coreRoot}) {
  final segments = packageRoot.pathSegments.where((s) => s.isNotEmpty);
  final found = _pubspecVersion(packageRoot);
  if (found == null ||
      segments.length < 3 ||
      segments.elementAt(segments.length - 3) != 'hosted' ||
      segments.last != '$package-$found') {
    return;
  }
  final release = _release(found);
  if (release == null || _compare(release, _minimumFamilyRelease) >= 0) {
    return;
  }
  final (major, minor, patch) = _minimumFamilyRelease;
  final minimum = '$major.$minor.$patch';
  final core = switch (coreRoot ?? _coreLibrary()?.resolve('../')) {
    final root? => _pubspecVersion(root),
    null => null,
  };
  throw UnsupportedError(
    '$package $found does not work with '
    '${core == null ? 'this mediapipe_core' : 'mediapipe_core $core'}, which '
    "bundles Google's MediaPipe $familyRuntimeVersion: the task options "
    'changed layout there, and $package reads the new layout from $minimum. '
    'Upgrade $package to $minimum or later (flutter pub upgrade $package).',
  );
}

/// Where `package:mediapipe_core/` resolves in the running hook, or null.
Uri? _coreLibrary() {
  try {
    return Isolate.resolvePackageUriSync(Uri.parse('package:mediapipe_core/'));
  } on Object {
    return null;
  }
}

/// The `version:` of the pubspec in [root], or null.
String? _pubspecVersion(Uri root) {
  final pubspec = File.fromUri(root.resolve('pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  try {
    final version = (loadYaml(pubspec.readAsStringSync()) as Map)['version'];
    return version is String ? version : null;
  } on Object {
    return null;
  }
}

/// [version]'s major, minor and patch, ignoring any pre-release or build
/// suffix, or null when it is not a plain version.
(int, int, int)? _release(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$').firstMatch(version);
  if (match == null) return null;
  return (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
}

int _compare((int, int, int) a, (int, int, int) b) => a.$1 != b.$1
    ? a.$1.compareTo(b.$1)
    : a.$2 != b.$2
    ? a.$2.compareTo(b.$2)
    : a.$3.compareTo(b.$3);

/// The arm64 binary from Google's framework zip for an iOS device or the
/// Simulator.
///
/// It keeps Google's file name, which Flutter names the framework after.
Future<File> _extractIosBinary(File zip, {required bool simulator}) {
  final name = zip.uri.pathSegments.last.replaceFirst('.framework.zip', '');
  return _derived(zip, '${simulator ? 'simulator' : 'device'}/$name', (
    copy,
  ) async {
    final path = '$name.framework/$name';
    final entry = ZipDecoder()
        .decodeBytes(await zip.readAsBytes())
        .findFile(path);
    if (entry == null) throw StateError('${zip.path} has no $path.');
    await copy.writeAsBytes(entry.readBytes()!, flush: true);
    // The simulator binary also holds x86_64; a hook bundles one
    // architecture.
    if (simulator) {
      await _run('xcrun', [
        'lipo',
        copy.path,
        '-thin',
        'arm64',
        '-output',
        copy.path,
      ]);
    }
  });
}

/// [name] derived from the verified [source] by [prepare], made once and
/// reused only while its bytes match the digest recorded when it was made.
Future<File> _derived(
  File source,
  String name,
  Future<void> Function(File copy) prepare,
) async {
  final file = File.fromUri(source.parent.uri.resolve(name));
  final record = File('${file.path}.sha256');
  if (await file.exists() && await record.exists()) {
    if (await _digest(file) == (await record.readAsString()).trim()) {
      return file;
    }
  }
  await file.parent.create(recursive: true);
  final temporary = await file.parent.createTemp('.prepare-');
  try {
    final copy = File.fromUri(
      temporary.uri.resolve(file.uri.pathSegments.last),
    );
    await source.copy(copy.path);
    await prepare(copy);
    await record.writeAsString(await _digest(copy));
    return await copy.rename(file.path);
  } finally {
    await temporary.delete(recursive: true);
  }
}

Future<String> _digest(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

Future<String> _run(String executable, List<String> arguments) async {
  final result = await Process.run(executable, arguments);
  if (result.exitCode != 0) {
    throw StateError(
      '$executable ${arguments.join(' ')} failed (${result.exitCode}):\n'
      '${result.stderr}',
    );
  }
  return result.stdout as String;
}
