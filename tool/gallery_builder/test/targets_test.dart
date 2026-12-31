import 'package:gallery_builder/models.dart';
import 'package:test/test.dart';

import '../../../packages/mediapipe-task-vision/vision_tasks.dart';

final targetTasks = galleryTargets(visionRuntimeTasks);

void main() {
  test('every task a target bundles has a pinned model', () {
    for (final MapEntry(key: target, value: tasks) in targetTasks.entries) {
      expect(models.keys, containsAll(tasks), reason: target);
    }
  });

  test('native targets bundle the vision tasks the vision hook accepts', () {
    for (final target in nativeTargets) {
      expect(
        targetTasks[target]!.difference(nonVisionTasks),
        visionRuntimeTasks[target]!.difference(tasksWithoutPage),
        reason: target,
      );
    }
    // Google's Windows libraries run the stateful segmenter too slowly to
    // offer.
    for (final target in ['windows/x64', 'windows/arm64']) {
      expect(
        targetTasks[target],
        isNot(contains('interactive_segmenter')),
        reason: target,
      );
    }
    expect(targetTasks['macos/arm64'], hasLength(models.length));
  });

  test('Mask Tracker is bundled on Linux and macOS and nowhere else', () {
    const offered = {'linux/x64', 'linux/arm64', 'macos/arm64'};
    for (final MapEntry(key: target, value: tasks) in targetTasks.entries) {
      expect(
        tasks.contains('mask_tracker'),
        offered.contains(target),
        reason: target,
      );
    }
  });

  test('no target bundles a task the gallery has no page for', () {
    // Every vision task the package offers anywhere is one or the other:
    // pinned for its page, or listed as having none. A task that lands in
    // the vision package and is put in neither fails here.
    for (final target in nativeTargets) {
      expect(
        {...models.keys, ...tasksWithoutPage},
        containsAll(visionRuntimeTasks[target]!),
        reason: target,
      );
    }
    expect(models.keys.toSet().intersection(tasksWithoutPage), isEmpty);
    for (final MapEntry(key: target, value: tasks) in targetTasks.entries) {
      expect(tasks.intersection(tasksWithoutPage), isEmpty, reason: target);
    }
    // The list is empty now, so the filter is checked with a task of its
    // own: named there, a vision task leaves every native target and nothing
    // else changes. The web list is written out by hand and not filtered.
    const pageless = {'interactive_segmenter'};
    final filtered = galleryTargets(visionRuntimeTasks, withoutPage: pageless);
    for (final target in nativeTargets) {
      expect(
        filtered[target],
        targetTasks[target]!.difference(pageless),
        reason: target,
      );
    }
    expect(filtered['web'], targetTasks['web']);
    expect(
      targetTasks['macos/arm64'],
      contains('interactive_segmenter'),
      reason: 'the filter had a task to drop',
    );
  });

  test('the web build lists only tasks Google serves in browsers', () {
    expect(webTasks, isNot(contains('text_proofreader')));
    expect(webTasks, isNot(contains('text_summarizer')));
    expect(webHostTestTasks.difference(webTasks), isEmpty);
  });
}
