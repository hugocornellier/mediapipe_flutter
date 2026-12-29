/// Google's official Python wheel the tests treat as ground truth on a host.
///
/// The reference tools run Google's own Python API from this wheel, and the
/// tests compare the family libraries with what it answered. Each receipt
/// records the wheel's and its C library's digests, which the tests check
/// against these pins. It is Google's `mediapipe-nightly` 1.1.0 release
/// candidate, a release older than the family libraries
/// (`familyRuntimeVersion`, Google's 1.5.0 release of December 18). Google
/// published 1.1.0 itself on October 6, 2026 and a 1.1.1 nightly on
/// October 13; the pins move with the next regeneration of every fixture.
/// The family libraries' CPU output matches this wheel exactly on macOS, and
/// since 1.3.0 their Metal output is within measured bounds of its Metal
/// output (`mediapipe_vision`'s `test/fixtures/macos_metal`).
typedef ReferenceWheel = ({
  String version,
  String url,
  String wheelSha256,
  String libraryName,
  String librarySha256,
});

/// Google's wheel for each host that generates references.
const referenceWheels = <String, ReferenceWheel>{
  'macos/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/22/e7/'
        '4ab757489c2a167e7e84ff627389e7476c12e4b4998a332a7189d8b98eb0/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-macosx_11_0_arm64.whl',
    wheelSha256:
        '357a587c9ecfe73150a955cefd3715d01c1b5b58d70f9b09b1a80cb7f8761b2c',
    libraryName: 'libmediapipe.dylib',
    librarySha256:
        'a9d0e783f1aef73aae4a0e2df46154ced7d3dcb9ccd36989c092592921afcad6',
  ),
  'linux/x64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/eb/ec/'
        '2caa83a45c295839e03a3dcbc3f2c883d5e07e128b1975a109420420b829/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-manylinux_2_28_x86_64.whl',
    wheelSha256:
        '634184cef1c39beb1bf0d0997a20e564c952303afc4cb42d18f2050a549393a2',
    libraryName: 'libmediapipe.so',
    librarySha256:
        '273e2ea1757c0e88e580c64829160f7711fdcd89ac2673a8fbbcab3058926087',
  ),
  'linux/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/70/5c/'
        '3967ed9ee966cd212bb6c02a4354ef91508131e728639457e65be7aa1b1b/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-manylinux_2_28_aarch64.whl',
    wheelSha256:
        '95e0df7c6fde228a8cc63cd2eccaf5adbdb0b6549807c5f23c0026908b7516f8',
    libraryName: 'libmediapipe.so',
    librarySha256:
        '6df1b1ed2a0e6f28c386ff4d9117d5d33c4b1ab8afe4e44513dd889f91ece065',
  ),
  'windows/x64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/e4/e9/'
        '1fb04b4463213710ed62f1be71b22670d82a2d46316126cc6e8fb9b841c5/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-win_amd64.whl',
    wheelSha256:
        'b3ce6b3b4a3e870195930cbd96f626f49ad192ab591df0d9846a24302f64c0ff',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '67671f2f1bb5bf5ffcf6c1e7567859247f8fac7f111878b7b9b7e30f4bd8e103',
  ),
  'windows/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/40/b4/'
        '1eca9cdad46b493d93365f751c3cb4024df4bf38e9fd405ac398e2cd7d05/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-win_arm64.whl',
    wheelSha256:
        '63826a3b70c74e2e496d7ee2218c92c78bd461655daabc459bf599aaf03f1230',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '0f1ad9e15b82b836e363d8748a1ea6fc8ed29566556a27789ed454eef295487d',
  ),
};

/// Google's wheel for the tasks whose answers [referenceWheels]' 1.1.0
/// cannot give: the Audio Transcriber and Text to Speech, new in Google's
/// 1.2.2 C API, the classic text tasks, whose Language Detector drops
/// low-probability languages since 1.1.0, and the Interactive Segmenter,
/// whose masks changed in 1.2.3. It is Google's `mediapipe` 1.5.0 release,
/// the release of December 18 that the family libraries also come from.
const releaseReferenceWheels = <String, ReferenceWheel>{
  'macos/arm64': (
    version: '1.5.0',
    url:
        'https://files.pythonhosted.org/packages/4e/8a/'
        'fa5091743e6c40176bd46bf4b5281937c53374ff0eec4a9b2b3c74f71549/'
        'mediapipe-1.5.0-py3-none-macosx_11_0_arm64.whl',
    wheelSha256:
        'bc0e7f2d19f75b8ff87ec6f160d7957e86ad6c03dc798ca1bb71700014605e72',
    libraryName: 'libmediapipe.dylib',
    librarySha256:
        '8050b7a778be4664b28c7eb8127d34c676e37e4882a168aeac1d6db5a866f480',
  ),
  'linux/x64': (
    version: '1.5.0',
    url:
        'https://files.pythonhosted.org/packages/6a/43/'
        '228438b0d3758fa2796fc0cdc3e01a6c5a193646c9b0f2bd1260c8008c95/'
        'mediapipe-1.5.0-py3-none-manylinux_2_28_x86_64.whl',
    wheelSha256:
        '1d1b1ef3be8037627342b19cfb8b16e482a406850d8c3f8439664b59774b6223',
    libraryName: 'libmediapipe.so',
    librarySha256:
        'cd003aecf1d3ffd83215a39752741ad1bfa3c7eb466ee8e0c8b115b156abc5bb',
  ),
  'linux/arm64': (
    version: '1.5.0',
    url:
        'https://files.pythonhosted.org/packages/10/08/'
        '1ff0bf755562962b3460a20c6c2305facdc167325a7143cdd556068223ca/'
        'mediapipe-1.5.0-py3-none-manylinux_2_28_aarch64.whl',
    wheelSha256:
        '348ac5dace0f7ae35562b4121192bde27662a08715358b2c297ce2bede211785',
    libraryName: 'libmediapipe.so',
    librarySha256:
        'fc25db699b3638ae1fe41f7c4eb61fa1599aad038529a3bdb0ad8831db7db61c',
  ),
  'windows/x64': (
    version: '1.5.0',
    url:
        'https://files.pythonhosted.org/packages/b3/e6/'
        '6dfe1e42762837831be891206f7a860acb5f6df56c0b911c03d58b6adcbf/'
        'mediapipe-1.5.0-py3-none-win_amd64.whl',
    wheelSha256:
        '7e259ee37ddbdfa3acf9f76f45d30ba366c78ac22c31093a0eeaaf05113eada7',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        'fdc0d37736b85c7c4646b3c2e223c06c7e70eb6371afbcecf3928ffacfe4cf63',
  ),
  'windows/arm64': (
    version: '1.5.0',
    url:
        'https://files.pythonhosted.org/packages/8e/99/'
        '6ce55112a527069beaff7bdc97bbc0f65b7d8bacd089ccbd2ab91e3ac913/'
        'mediapipe-1.5.0-py3-none-win_arm64.whl',
    wheelSha256:
        'a30ba3ef45817555fd0622057861741165aa1bf3b5935e9e504aa203b566b454',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '786b7b9fdbf4e2b01a790b3f91adcbf79695c01d09a04e890901df212efa3f13',
  ),
};

/// The [referenceWheels] row for [target] (such as `macos/arm64`), or null
/// where no host generates references.
ReferenceWheel? referenceWheel(String target) => referenceWheels[target];

/// The [releaseReferenceWheels] row for [target], or null where no host
/// generates references with it.
ReferenceWheel? releaseReferenceWheel(String target) =>
    releaseReferenceWheels[target];
