import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_gallery/catalog.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

TaskPlatform _on(String system, String architecture, [String? version]) =>
    TaskPlatform(
      operatingSystem: system,
      architecture: architecture,
      version: version,
    );

/// Where a build that bundled Mask Tracker shows its tile: the platforms the
/// vision package offers the task on, and no other.
void main() {
  List<String> tiles(TaskPlatform platform) => [
    for (final task in supportedTasks(platform, {'mask_tracker'}))
      if (task.hasOwnPage) task.id,
  ];

  test('Mask Tracker has a tile on Linux and on macOS 14 or later', () {
    for (final platform in [
      _on('linux', 'x64'),
      _on('linux', 'arm64'),
      _on('macos', 'arm64', '14.0'),
      _on('macos', 'arm64', '15.0'),
    ]) {
      expect(tiles(platform), ['mask_tracker'], reason: '$platform');
    }
  });

  test('Mask Tracker has no tile elsewhere, bundled or not', () {
    for (final platform in [
      _on('windows', 'x64'),
      _on('windows', 'arm64'),
      _on('android', 'arm64'),
      _on('android', 'x64'),
      _on('ios', 'arm64'),
      _on('macos', 'arm64', '13.0'),
      _on('macos', 'x64', '15.0'),
      const TaskPlatform(
        operatingSystem: 'web',
        architecture: 'unknown',
        gpu: 'WebGPU apple apple',
        browserEngine: BrowserEngine.blink,
      ),
    ]) {
      expect(tiles(platform), isEmpty, reason: '$platform');
    }
    // Not bundled, it has none where the package offers it either.
    expect(supportedTasks(_on('linux', 'x64'), const {}), isEmpty);
  });
}
