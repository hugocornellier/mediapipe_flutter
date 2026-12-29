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
/// libraries: the 1.5.0 release build of December 18, 2026.
const familyRuntimeVersion = '1.5.0';

/// Google's archive of the December 18, 2026 build, where the hooks download
/// Google's libraries: each one is read from it with HTTP range requests,
/// without the rest of the archive.
///
/// `hooks.user_defines.mediapipe_core.asset_source` replaces it for offline
/// and mirrored builds: a directory or URL holding each file under its
/// SHA-256.
const familyRuntimeArchiveUrl =
    'https://storage.googleapis.com/mediapipe-assets/prebuilts/'
    'mediapipe_tasks_c/1.5.0/mediapipe_tasks_c_1.5.0.zip';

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
/// Every file comes from Google's release build of December 18, 2026
/// (MediaPipe 1.5.0), unmodified. iOS has one framework zip for devices and
/// one for the Simulator.
const familyRuntimes = <String, Map<String, FamilyRuntime>>{
  'vision': {
    'macos/arm64': FamilyRuntime(
      'vision/darwin_arm64/libmediapipe_tasks_vision.dylib',
      'b419604dfbad1cf4dd4a6ff8ff565177beae5cadb4ad7fa5deb6068f5a3fe775',
      26364240,
    ),
    'android/arm64': FamilyRuntime(
      'vision/android_arm64-v8a/libmediapipe_tasks_vision.so',
      '649853e32a8e178d87c0e857dca67087125a3029d9ffd676e2968930d30246d2',
      17347992,
    ),
    'android/arm': FamilyRuntime(
      'vision/android_armeabi-v7a/libmediapipe_tasks_vision.so',
      '9d84a4850f2e859969620959f65e378657d81d772db25f8fe3ae58e01c8e0f62',
      12480308,
    ),
    'android/x64': FamilyRuntime(
      'vision/android_x86_64/libmediapipe_tasks_vision.so',
      'bc1beea700f81a7f8a482d82078b73c25f8f85456160a0a38432a7bfe38bcac4',
      21541208,
    ),
    'ios/arm64': FamilyRuntime(
      'vision/ios_arm64/MediaPipeTasksVisionC.framework.zip',
      '8a48c2a91ef9485df4aeadc26e84c10315d3a8faeb3d19359c345a76a7bf62b1',
      8822318,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'vision/ios_simulator/MediaPipeTasksVisionC.framework.zip',
      'add61a8a7f616a731ad949fb6f7342efa9d7a6ec246bdc8d6fc58c68e36b5e60',
      19095237,
    ),
    'linux/x64': FamilyRuntime(
      'vision/linux_x86_64/libmediapipe_tasks_vision.so',
      '63c66d378ecb2eeaf86403a1802ceca12597e1053de0dc622213331b6fe5ff22',
      37625856,
    ),
    'linux/arm64': FamilyRuntime(
      'vision/linux_arm64/libmediapipe_tasks_vision.so',
      '108e168a7eead2ae9b92642c149a0e867b7585f23963956cb3bbc36c40b5501c',
      33367984,
    ),
    'windows/x64': FamilyRuntime(
      'vision/windows_x86_64/mediapipe_tasks_vision.dll',
      '7c0354852ab4527ab78cfbb573f3592025a1cc0f6063b51cd6f53612702ea7c8',
      51176960,
    ),
    'windows/arm64': FamilyRuntime(
      'vision/windows_arm64/mediapipe_tasks_vision.dll',
      '6619d18ddb99fe5fae4492168ebbbb34d91241ac64a2f0d6283a563cc5339c7f',
      40154112,
    ),
  },
  'text': {
    'macos/arm64': FamilyRuntime(
      'text/darwin_arm64/libmediapipe_tasks_text.dylib',
      'f4aa26af1a2d10b6d82a55f667a0555729c2cc1fd736958e21dd9d7c527616f1',
      22002064,
    ),
    'android/arm64': FamilyRuntime(
      'text/android_arm64-v8a/libmediapipe_tasks_text.so',
      '130ea9f41aec7dbacd8de53e1e4279541b8592ab261099d5f619163ef57d7ae3',
      15283856,
    ),
    'android/arm': FamilyRuntime(
      'text/android_armeabi-v7a/libmediapipe_tasks_text.so',
      'cfb37cc7b0e344146fcfb1f2c6430f4a07455579df58db0bdd0c9225fe83c98d',
      10719976,
    ),
    'android/x64': FamilyRuntime(
      'text/android_x86_64/libmediapipe_tasks_text.so',
      'e3642c4d5f26511585fdc0074cf934edd63476de56beb6f0f60a85d7fea00951',
      18978128,
    ),
    'ios/arm64': FamilyRuntime(
      'text/ios_arm64/MediaPipeTasksTextC.framework.zip',
      '2e2b7c29e40ea9d844f5c6b1cb15983e7a12bae1fbed4931e3c7e517d085f99a',
      7942893,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'text/ios_simulator/MediaPipeTasksTextC.framework.zip',
      'c8f94529883412f36189dab8da64234f8c3698819feba3987b2be304fe61c468',
      16666407,
    ),
    'linux/x64': FamilyRuntime(
      'text/linux_x86_64/libmediapipe_tasks_text.so',
      'f53305803ff29ec3765227ceda8ebbc93ab4dcf0ffd4102e7d848c069cade24a',
      24394368,
    ),
    'linux/arm64': FamilyRuntime(
      'text/linux_arm64/libmediapipe_tasks_text.so',
      '9602a045d1b4d1815e52f38fca66252c44ce37c9ed354ab6aa293b80362e413a',
      21822176,
    ),
    'windows/x64': FamilyRuntime(
      'text/windows_x86_64/mediapipe_tasks_text.dll',
      '99a753e6b024a8387ff9cfcbbb7e92095bd7305ee54881d4f2e8e88b16253e86',
      49199616,
    ),
    'windows/arm64': FamilyRuntime(
      'text/windows_arm64/mediapipe_tasks_text.dll',
      '3dc7323c50d730d92fe6a2e14bd53f1bb438aa0e56e4b51d072831ebdd45e081',
      39109120,
    ),
  },
  'audio': {
    'macos/arm64': FamilyRuntime(
      'audio/darwin_arm64/libmediapipe_tasks_audio.dylib',
      '88e15782effbaa55cfddcf230603264e6c607e0a48e9ecb685aa70ae21119a2e',
      25662384,
    ),
    'android/arm64': FamilyRuntime(
      'audio/android_arm64-v8a/libmediapipe_tasks_audio.so',
      '91bde267ea3c9fa5f9f1d2cc8c492320d448f729ebd364acb6668a21d355b632',
      17419152,
    ),
    'android/arm': FamilyRuntime(
      'audio/android_armeabi-v7a/libmediapipe_tasks_audio.so',
      '5de58cf28bff668b4b1371fde49320ec962769cad58c33b0288fe6d93b26ca7a',
      12355560,
    ),
    'android/x64': FamilyRuntime(
      'audio/android_x86_64/libmediapipe_tasks_audio.so',
      'e1c00d22a68118d19a2c5590a7253aa86fcc07d981f93e4cab67ce518796fcba',
      21439632,
    ),
    'ios/arm64': FamilyRuntime(
      'audio/ios_arm64/MediaPipeTasksAudioC.framework.zip',
      'beeed8665c79564aad58a81e91e69af09607756dfed61fdc7501910f32a66b1b',
      9188167,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'audio/ios_simulator/MediaPipeTasksAudioC.framework.zip',
      '470031ca4ad1d6058d43b7a4eb59ac78c2cae9ff4f89cdad5a381f21f94a6595',
      19206652,
    ),
    'linux/x64': FamilyRuntime(
      'audio/linux_x86_64/libmediapipe_tasks_audio.so',
      '4c6207e389acad186096fd8afa8b2e601cfaf445eacdce761bdc7f8ce87e265e',
      43805600,
    ),
    'linux/arm64': FamilyRuntime(
      'audio/linux_arm64/libmediapipe_tasks_audio.so',
      'a972c07f8f3adcddb1b9a40db083aff255adcc4135be780d0ce1e8010afcf527',
      39657504,
    ),
    'windows/x64': FamilyRuntime(
      'audio/windows_x86_64/mediapipe_tasks_audio.dll',
      '653a714a716d0fdbd494d292f2efe8b49efd13120824a5e8d05a0c2edc008784',
      53636096,
    ),
    'windows/arm64': FamilyRuntime(
      'audio/windows_arm64/mediapipe_tasks_audio.dll',
      '1f8f0735d29408edae4c7445d915cb944b61f6923188a5d7ec94868778eabea4',
      42891776,
    ),
  },
  'retrieval': {
    'macos/arm64': FamilyRuntime(
      'retrieval/darwin_arm64/libmediapipe_tasks_retrieval.dylib',
      '894309efbef072810e393cfd813e591403043c9b16cda02b6c5dff61c68475cb',
      10392944,
    ),
    'android/arm64': FamilyRuntime(
      'retrieval/android_arm64-v8a/libmediapipe_tasks_retrieval.so',
      '4abf07da60b048d26a5f2a0fc4eb670f5ef5b990be7cf6902d25cf9f083ffbd1',
      12191832,
    ),
    'android/arm': FamilyRuntime(
      'retrieval/android_armeabi-v7a/libmediapipe_tasks_retrieval.so',
      '27231eb2a86021257e964358c4cd21d5ff534ff67ff875aee150e0815981a121',
      8562996,
    ),
    'android/x64': FamilyRuntime(
      'retrieval/android_x86_64/libmediapipe_tasks_retrieval.so',
      '2f5b5bffe1d89129452f3d4d0af90efe8eb7da89cab2dd06938b6127f641c979',
      15493592,
    ),
    'ios/arm64': FamilyRuntime(
      'retrieval/ios_arm64/MediaPipeTasksRetrievalC.framework.zip',
      '700d169db1382016007655b468882d89c2f345f2eca2e4a5415ddbf750d939d5',
      4024976,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'retrieval/ios_simulator/MediaPipeTasksRetrievalC.framework.zip',
      '3bd4c49d43b6e264d5fb1f4f843669ef0178cb895989334587a2eb3a196c48ec',
      8992603,
    ),
    'linux/x64': FamilyRuntime(
      'retrieval/linux_x86_64/libmediapipe_tasks_retrieval.so',
      'd05136cb82e65c129476953ded623d339eb304ccb0ba25d404cdf478d0a301a3',
      20444064,
    ),
    'linux/arm64': FamilyRuntime(
      'retrieval/linux_arm64/libmediapipe_tasks_retrieval.so',
      'e3534f1e408af0b86fa016267dd241e361268428fe711434ca3ae496ddf94cba',
      18168704,
    ),
    'windows/x64': FamilyRuntime(
      'retrieval/windows_x86_64/mediapipe_tasks_retrieval.dll',
      '9825912a2cfc47def1f95fa45736da8bb7dc9973131a3c610bf5ed2f6722691c',
      41932800,
    ),
    'windows/arm64': FamilyRuntime(
      'retrieval/windows_arm64/mediapipe_tasks_retrieval.dll',
      'cc79d9f2bc2228d5e5d8fcb8b25c327e1026c3ec3f636946c1bf38937312d876',
      33136640,
    ),
  },
  'decision': {
    'macos/arm64': FamilyRuntime(
      'decision/darwin_arm64/libmediapipe_tasks_decision.dylib',
      '38a9de4286df24068a03e575676296db2a80d8672ae57875b275560d43752529',
      9314528,
    ),
    'android/arm64': FamilyRuntime(
      'decision/android_arm64-v8a/libmediapipe_tasks_decision.so',
      '595920bc7de422d52effabd9eaa24cff6e8fa79682bcfc6b7374bab30ee7df00',
      11811800,
    ),
    'android/arm': FamilyRuntime(
      'decision/android_armeabi-v7a/libmediapipe_tasks_decision.so',
      'c4680f1b4c4be0356df91df11a1ca446bb1662c8a3fbf36718168973bf54ad20',
      8313268,
    ),
    'android/x64': FamilyRuntime(
      'decision/android_x86_64/libmediapipe_tasks_decision.so',
      '4caa20f4d96acd7524f314a7212bda08d60ca5ec00f57029e667a71a26330c2f',
      15113112,
    ),
    'ios/arm64': FamilyRuntime(
      'decision/ios_arm64/MediaPipeTasksDecisionC.framework.zip',
      '77b893116c5ea2eee583f5cd41305700e95f14beb2c9fa8bea141a138cc83e95',
      6019004,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'decision/ios_simulator/MediaPipeTasksDecisionC.framework.zip',
      'f02e221454339821d93f3b87dd4e3008b6cf57bb7a2f547b5db447d321120c9d',
      13096343,
    ),
    'linux/x64': FamilyRuntime(
      'decision/linux_x86_64/libmediapipe_tasks_decision.so',
      '9d8c14be2e2cb01eca619ef09a47ce34a690e8a93c7cadeba0a3e2468e37ff92',
      34947856,
    ),
    'linux/arm64': FamilyRuntime(
      'decision/linux_arm64/libmediapipe_tasks_decision.so',
      'def917cdd9ad8d1008a05719a774d6dc3cb7e7ef30af07bce0f242282aaedea4',
      31042384,
    ),
    'windows/x64': FamilyRuntime(
      'decision/windows_x86_64/mediapipe_tasks_decision.dll',
      '421f253c9db2e27a0758b5c728319d06fc691787c91c0bb31e5c33293d275ab9',
      41443840,
    ),
    'windows/arm64': FamilyRuntime(
      'decision/windows_arm64/mediapipe_tasks_decision.dll',
      'd4545c92bddf3ad3c6575ae056c414446f8bc731403119fddb9de139e7aa5f16',
      32514048,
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

/// The families whose oldest release is later than [_minimumFamilyRelease].
/// 0.7.0 moved to MediaPipe 1.4.0, whose `MpTextEmbedderOptions` ends in a
/// `sentence_piece_model_path` that an older `mediapipe_text` does not
/// allocate. No other family's options changed layout in 1.4.0.
///
/// 0.8.0 moved to MediaPipe 1.5.0, which changed two more:
///
/// - `MpAudioTranscriberOptions` ends in a `language` that `mediapipe_audio`
///   allocates from 0.7.0.
/// - `MpSemanticRetrieverOptions` lost its `text_embedder` and
///   `image_embedder` fields, and Universal Embedder's audio calls changed.
///   `mediapipe_retrieval` 0.7.0 was published with the 1.4.0 layout, so the
///   1.5.0 layout starts with 0.8.0.
///
/// The decision headers are the same in 1.4.0 and 1.5.0, and so are the
/// vision ones but for the new `mask_tracker.h`, which changes no existing
/// struct.
const _laterMinimumFamilyReleases = {
  'mediapipe_audio': (0, 7, 0),
  'mediapipe_retrieval': (0, 8, 0),
  'mediapipe_text': (0, 7, 0),
};

/// Stops the build when [packageRoot] is a pub.dev release of [package]
/// older than its minimum ([_laterMinimumFamilyReleases], or
/// [_minimumFamilyRelease]), which would pass this core's libraries options
/// laid out for an older MediaPipe.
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
  final oldest = _laterMinimumFamilyReleases[package] ?? _minimumFamilyRelease;
  if (release == null || _compare(release, oldest) >= 0) {
    return;
  }
  final (major, minor, patch) = oldest;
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
