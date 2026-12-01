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
/// libraries: the 1.3.0 release build of November 30, 2026.
const familyRuntimeVersion = '1.3.0';

/// Google's archive of the November 30, 2026 build, where the hooks download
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
/// Every file comes from Google's release build of November 30, 2026
/// (MediaPipe 1.3.0), unmodified. iOS has one framework zip for devices and
/// one for the Simulator.
const familyRuntimes = <String, Map<String, FamilyRuntime>>{
  'vision': {
    'macos/arm64': FamilyRuntime(
      'vision/darwin_arm64/libmediapipe_tasks_vision.dylib',
      '79efd3716bd1cf7d9c87cf2f16905d6aef522abab4adc02db4a77c70aa59dca0',
      29890640,
    ),
    'android/arm64': FamilyRuntime(
      'vision/android_arm64-v8a/libmediapipe_tasks_vision.so',
      '0cdb8fe64294fae55c34a8163ef99e07b517ed2df993dda69b46d57712ba8424',
      18992016,
    ),
    'android/arm': FamilyRuntime(
      'vision/android_armeabi-v7a/libmediapipe_tasks_vision.so',
      'c0bd83f6c2f7280f6a476777af95fbb8d3f2bcd0f625e02c1a824fce70071498',
      13679080,
    ),
    'android/x64': FamilyRuntime(
      'vision/android_x86_64/libmediapipe_tasks_vision.so',
      '311d458224908fad2621548ecab7129d7adf407cfdb478fd1374eadb3f053e62',
      23318416,
    ),
    'ios/arm64': FamilyRuntime(
      'vision/ios_arm64/MediaPipeTasksVisionC.framework.zip',
      'eca59bdb6f7e72aafc3412b0f3e673700a23fe16d39591990591df19accee874',
      9230806,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'vision/ios_simulator/MediaPipeTasksVisionC.framework.zip',
      '0e5a23d1f526dc54d61f44ebe14a317801cedc6aa0257a12a435c09379ac169c',
      19971718,
    ),
    'linux/x64': FamilyRuntime(
      'vision/linux_x86_64/libmediapipe_tasks_vision.so',
      '967560c506a28acd20446f19037ffed9609159108b83f9a1c53d32812ce05a7e',
      41043552,
    ),
    'linux/arm64': FamilyRuntime(
      'vision/linux_arm64/libmediapipe_tasks_vision.so',
      '4bcf4ce1f1385e0cd2908b2bed8b805c57166908a9b13e3228fb656cf6bee893',
      36967432,
    ),
    'windows/x64': FamilyRuntime(
      'vision/windows_x86_64/mediapipe_tasks_vision.dll',
      'edaa8f66264e4602b5dd384942f00b55efdf1c0410f43eef7eb132edfafde03b',
      29902848,
    ),
    'windows/arm64': FamilyRuntime(
      'vision/windows_arm64/mediapipe_tasks_vision.dll',
      '29893e0957666fec978521d9fd8f80be837dde8f78160bfefc1955fa4233dc5e',
      23045632,
    ),
  },
  'text': {
    'macos/arm64': FamilyRuntime(
      'text/darwin_arm64/libmediapipe_tasks_text.dylib',
      '5750619039c25dc367c0fb70da6ff8a90f86bacfc6460be32376d41597ec203f',
      28362112,
    ),
    'android/arm64': FamilyRuntime(
      'text/android_arm64-v8a/libmediapipe_tasks_text.so',
      '0fc0888cd4023f85a0ecec625751b7025131765b48db9940e8eb434ece3a7e69',
      18006736,
    ),
    'android/arm': FamilyRuntime(
      'text/android_armeabi-v7a/libmediapipe_tasks_text.so',
      '5f788e94ed089d41566968677949bc8d98f71bb9258dc0d8d8ec1c680d071dc5',
      12599784,
    ),
    'android/x64': FamilyRuntime(
      'text/android_x86_64/libmediapipe_tasks_text.so',
      '70876d4e88142c96935949b8c4dc085cb127a38e56ff5d5855eb63dfcf403ad7',
      21935312,
    ),
    'ios/arm64': FamilyRuntime(
      'text/ios_arm64/MediaPipeTasksTextC.framework.zip',
      '75686a2d0cc065c323f6570849868c95a515501016bd88b36aafaf2d75243686',
      8899961,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'text/ios_simulator/MediaPipeTasksTextC.framework.zip',
      'bcbf9d1f78d60784e49030bac8bdd361403f052880258787b312f794383768f1',
      18966398,
    ),
    'linux/x64': FamilyRuntime(
      'text/linux_x86_64/libmediapipe_tasks_text.so',
      'b092e42d45b003713056e778f53e452097919444b66e785cf4121637c18f1054',
      42815248,
    ),
    'linux/arm64': FamilyRuntime(
      'text/linux_arm64/libmediapipe_tasks_text.so',
      'cb50f4dc3c73bc1def059e873d041519d2df84f2e803789015ca5d8bf47aef67',
      39043824,
    ),
    'windows/x64': FamilyRuntime(
      'text/windows_x86_64/mediapipe_tasks_text.dll',
      'ebe967ed9a4dd0a1934d90d8908c48bd61e52ed1cd69eb84b2f528dd75964e23',
      31097856,
    ),
    'windows/arm64': FamilyRuntime(
      'text/windows_arm64/mediapipe_tasks_text.dll',
      '4be427dcae68579bdedf770628a6cbe61faa75ce94720ebcbc2a3b877db44e64',
      24754688,
    ),
  },
  'audio': {
    'macos/arm64': FamilyRuntime(
      'audio/darwin_arm64/libmediapipe_tasks_audio.dylib',
      'f59bcc705c1a2ff07747aae71372d68e2cebfb504dfb43093c51e91accdda513',
      27104960,
    ),
    'android/arm64': FamilyRuntime(
      'audio/android_arm64-v8a/libmediapipe_tasks_audio.so',
      '16ce3d317d2907abc4395adc55fd48ba614c1966fd7fa18ffaa14ede7d84c70e',
      17467856,
    ),
    'android/arm': FamilyRuntime(
      'audio/android_armeabi-v7a/libmediapipe_tasks_audio.so',
      'f31595271e5cddbd0983ed5ca7c3ae26834909d7f82e30e69cfd2f742f2dba3d',
      12337064,
    ),
    'android/x64': FamilyRuntime(
      'audio/android_x86_64/libmediapipe_tasks_audio.so',
      '2cd713cb134b7a31aa6175af06b9a37cf2c204b939aa9c71bf601585c146952c',
      21438096,
    ),
    'ios/arm64': FamilyRuntime(
      'audio/ios_arm64/MediaPipeTasksAudioC.framework.zip',
      '0b50f5468a8df15329d20380524f2e8a81cf536e270b6e1dc3a661541043c45b',
      9055512,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'audio/ios_simulator/MediaPipeTasksAudioC.framework.zip',
      'e52d9e4b99ecb5debdd5ce780d13b30235bc3c89a53bca4cea74e8ee24cc21da',
      19364079,
    ),
    'linux/x64': FamilyRuntime(
      'audio/linux_x86_64/libmediapipe_tasks_audio.so',
      '689d62ec910e6ff72a580e482b3b93a109dd4fc68cf1c4175c8dca904542aceb',
      44289520,
    ),
    'linux/arm64': FamilyRuntime(
      'audio/linux_arm64/libmediapipe_tasks_audio.so',
      '38247a70d1c5b2b1bff8c62acd68138c4f429496cce223ba4da3111383594992',
      40394296,
    ),
    'windows/x64': FamilyRuntime(
      'audio/windows_x86_64/mediapipe_tasks_audio.dll',
      'a771f7508e2427e8e9e65bbe6185098effc1b8d49a7359a8767577eb619a8ffc',
      53260288,
    ),
    'windows/arm64': FamilyRuntime(
      'audio/windows_arm64/mediapipe_tasks_audio.dll',
      '96ac52bd409224eb455e78cbdf1d09b0147df0c277722b77d7a643c9a67aa7b1',
      42670592,
    ),
  },
  'retrieval': {
    'macos/arm64': FamilyRuntime(
      'retrieval/darwin_arm64/libmediapipe_tasks_retrieval.dylib',
      'e066f3d430704566ae4ac7fc3b49ff4ed16de52a615e1b62ac8fc289de7d4221',
      27877792,
    ),
    'android/arm64': FamilyRuntime(
      'retrieval/android_arm64-v8a/libmediapipe_tasks_retrieval.so',
      'bf0ce181f1880e8ce6231fd1cb9cd8b0e0aa8da660315086db2e439ab5a9dd26',
      17521552,
    ),
    'android/arm': FamilyRuntime(
      'retrieval/android_armeabi-v7a/libmediapipe_tasks_retrieval.so',
      'cc7e4e76fe7570389084f84a52b698232bcd1461ab70c5ac6335203e3bfe6da4',
      12528104,
    ),
    'android/x64': FamilyRuntime(
      'retrieval/android_x86_64/libmediapipe_tasks_retrieval.so',
      '4f3342fda7967a7ab734e565bb3cd99beafde1a0ae67b004039245f795547425',
      21705104,
    ),
    'ios/arm64': FamilyRuntime(
      'retrieval/ios_arm64/MediaPipeTasksRetrievalC.framework.zip',
      'b6030a4062a86aa8df42170b99f6b9732904fa5e67d5443a06e480147dd7fb11',
      8724098,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'retrieval/ios_simulator/MediaPipeTasksRetrievalC.framework.zip',
      '465e96f7b42b227f8d748f2073c69ab9fd9949e0cf003f8a342affa1646caefc',
      18927168,
    ),
    'linux/x64': FamilyRuntime(
      'retrieval/linux_x86_64/libmediapipe_tasks_retrieval.so',
      'be29d720c68db6ed6f781c1d651b2b2ef5823a42f309aabad2bb7ba3c66903df',
      33473424,
    ),
    'linux/arm64': FamilyRuntime(
      'retrieval/linux_arm64/libmediapipe_tasks_retrieval.so',
      '5b1153c94028754593bb250ba3be39fe6370bf8a626a6026ddf4b36d5d5c4c10',
      30056608,
    ),
    'windows/x64': FamilyRuntime(
      'retrieval/windows_x86_64/mediapipe_tasks_retrieval.dll',
      '693bb091206cf55cd4bc62da393a572f89aeec8cbce8c52d563a4cda5614522b',
      27891200,
    ),
    'windows/arm64': FamilyRuntime(
      'retrieval/windows_arm64/mediapipe_tasks_retrieval.dll',
      '191e1e2d55623ebe17376eb18df9a4e480a792869a6b4388ce7492cd2d1fcb56',
      21418496,
    ),
  },
  'decision': {
    'macos/arm64': FamilyRuntime(
      'decision/darwin_arm64/libmediapipe_tasks_decision.dylib',
      '69d39afba09c0cf50acf82a57472460e1b972e27d19ee90746856feac15b6502',
      14066032,
    ),
    'android/arm64': FamilyRuntime(
      'decision/android_arm64-v8a/libmediapipe_tasks_decision.so',
      '93b30d26bfbb5423fe5cd8585fd5c5080d7403b82f2a749f71e06ba7d7266604',
      13466832,
    ),
    'android/arm': FamilyRuntime(
      'decision/android_armeabi-v7a/libmediapipe_tasks_decision.so',
      'b10053cb926735d7822815750a7d2185b5aba925b8eab4d9eb6abb334c80b2da',
      9487272,
    ),
    'android/x64': FamilyRuntime(
      'decision/android_x86_64/libmediapipe_tasks_decision.so',
      'b23e767729a9257085288a82253b12b1ae01f16a563a8b4bf5a869231a872806',
      16917584,
    ),
    'ios/arm64': FamilyRuntime(
      'decision/ios_arm64/MediaPipeTasksDecisionC.framework.zip',
      '673fb7154e259d111c833d07d928dd736fc0a719ee0974addcadeb0e6063c955',
      6581797,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'decision/ios_simulator/MediaPipeTasksDecisionC.framework.zip',
      '6ad7e3f5d1794541c4f670d3858d28548fd752d8867aba39617fe2a43abe7811',
      14268223,
    ),
    'linux/x64': FamilyRuntime(
      'decision/linux_x86_64/libmediapipe_tasks_decision.so',
      '7365542c83ee23f13d84655f48af920a431284a8e68538953f7be8348493a5a6',
      37917744,
    ),
    'linux/arm64': FamilyRuntime(
      'decision/linux_arm64/libmediapipe_tasks_decision.so',
      'be988befea52c942acf3d9c35f3397034af470ddddb56ee33afc7e769ac0b8b1',
      34195408,
    ),
    'windows/x64': FamilyRuntime(
      'decision/windows_x86_64/mediapipe_tasks_decision.dll',
      '15df9ea94a88e5c8a4fb7c50360f6f3734c74f7b8d0c59bfe9264b0c22123579',
      43658240,
    ),
    'windows/arm64': FamilyRuntime(
      'decision/windows_arm64/mediapipe_tasks_decision.dll',
      '3db1357f628aec97b6c5e0c36b101a409f8f8a789a28ee8559a8fb459b511f91',
      34714112,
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
/// 0.3.0 moved to MediaPipe 1.2.3, whose `MpBaseOptions` grew from 72 to 80
/// bytes, so every task's options after it moved by 8.
const _minimumFamilyRelease = (0, 3, 0);

/// Stops the build when [packageRoot] is a pub.dev release of [package]
/// older than [_minimumFamilyRelease], which would pass this core's
/// libraries options laid out for MediaPipe 1.2.2.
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
