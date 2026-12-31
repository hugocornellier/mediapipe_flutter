import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_gallery/live/video_frame_image.dart';
import 'package:mediapipe_gallery/track/object_mask_overlay.dart';
import 'package:mediapipe_gallery/track/tracker_controller.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import 'support/fake_mask_tracker.dart';

/// The tracker controller over a fake backend and a fake clip of four
/// frames, one of which repeats a timestamp: what it calls, in which order,
/// and what it shows. Needs no model and no native library.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeMaskTracker backend;
  late FakeClip clip;

  // The image of every frame the controller converts, in order: the first
  // frame's, then one per frame decoded to be tracked.
  late List<ui.Image> pictures;

  setUp(() {
    backend = FakeMaskTracker();
    clip = FakeClip()..install();
    pictures = [];
  });

  tearDown(() => clip.uninstall());

  TrackerController controllerOn(Future<MaskTracker> Function() open) =>
      TrackerController(
        openTracker: open,
        path: '/clips/scene.mp4',
        name: 'scene.mp4',
        prepare: (frame) async {
          final prepared = await prepareFrame(frame);
          pictures.add(prepared.picture);
          return prepared;
        },
      );

  Future<TrackerController> opened() async {
    final controller = controllerOn(() async => backend.tracker());
    await controller.open();
    expect(controller.error, isNull);
    return controller;
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 400; i++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('The controller did not reach the expected state.');
  }

  // Waits for the file and the tracker to be released before the mocked
  // channel goes away.
  Future<void> finish(TrackerController controller) async {
    await controller.close();
    controller.dispose();
  }

  final point = ObjectSelection(
    positivePoints: [const NormalizedKeypoint(x: 0.25, y: 0.25)],
  );

  test('opens paused on the first frame, with nothing tracked', () async {
    final controller = await opened();
    expect(controller.loading, isFalse);
    expect(controller.playing, isFalse);
    expect(controller.done, isFalse);
    expect(controller.picture, isNotNull);
    expect(controller.frameSize, const Size(2, 2));
    expect(controller.overlay, isNull);
    expect(controller.frames, 0);
    expect(controller.entries, isEmpty);
    expect(controller.canSelect, isTrue);
    expect(controller.canPlay, isTrue);
    expect(backend.calls, isEmpty);
    expect(clip.calls, ['open', 'next']);
    await finish(controller);
  });

  test('an object added while paused tracks one frame: the first frame, '
      'then the next', () async {
    final controller = await opened();
    controller.select(point);
    // Listed at once, without a share until a frame has it.
    expect(controller.entries.single.id, 1);
    expect(controller.entries.single.share, isNull);
    await until(() => controller.frames == 1);
    expect(backend.calls, ['add 1', 'track 0']);
    expect(backend.selections[1], same(point));
    expect(controller.entries.single.share, 0.25);
    expect(controller.entries.single.lost, isFalse);
    expect(controller.overlay, isNotNull);
    expect(controller.playing, isFalse);

    controller.select(
      ObjectSelection(
        box: const RectF(left: 0.1, top: 0.1, right: 0.6, bottom: 0.6),
      ),
    );
    await until(() => controller.frames == 2);
    expect(backend.calls, ['add 1', 'track 0', 'add 2', 'track 33']);
    expect(controller.entries.map((entry) => entry.id), [1, 2]);
    expect(controller.entries.map((entry) => entry.share), [0.25, 0.25]);
    expect(controller.failure, isNull);
    await finish(controller);
  });

  test('play tracks every frame once with its own timestamp, skips a '
      'repeated one and stops at the end', () async {
    final controller = await opened();
    controller.play();
    expect(controller.playing, isTrue);
    await until(() => controller.done);
    expect(backend.timestamps, [0, 33, 67]);
    expect(controller.frames, 3);
    expect(controller.duplicates, 1);
    expect(controller.playing, isFalse);
    expect(controller.failure, isNull);
    // A finished clip plays no more and takes no new object.
    expect(controller.canPlay, isFalse);
    expect(controller.canSelect, isFalse);
    controller
      ..play()
      ..select(point);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(backend.calls, ['track 0', 'track 33', 'track 67']);
    expect(controller.entries, isEmpty);
    await finish(controller);
  });

  test('calls made while playing run between two frames, in the order they '
      'were made', () async {
    final controller = await opened();
    backend.gate = Completer<void>();
    controller.play();
    await until(() => backend.calls.isNotEmpty);
    // The first frame is in progress: these wait for it.
    controller
      ..select(point)
      ..select(point)
      ..remove(1);
    backend.gate!.complete();
    backend.gate = null;
    await until(() => controller.done);
    expect(backend.calls, [
      'track 0',
      'add 1',
      'add 2',
      'remove 1',
      'track 33',
      'track 67',
    ]);
    expect(controller.entries.single.id, 2);
    expect(controller.entries.single.share, 0.25);
    await finish(controller);
  });

  test('pause stops after the frame in progress; play continues', () async {
    final controller = await opened();
    backend.gate = Completer<void>();
    controller.play();
    await until(() => backend.calls.isNotEmpty);
    controller.pause();
    backend.gate!.complete();
    backend.gate = null;
    await until(() => controller.frames == 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(backend.timestamps, [0]);
    expect(controller.playing, isFalse);
    expect(controller.done, isFalse);
    // Twice in a row starts one run, not two.
    controller
      ..play()
      ..pause()
      ..play();
    await until(() => controller.done);
    expect(backend.timestamps, [0, 33, 67]);
    await finish(controller);
  });

  test('removing while paused takes the mask off the frame on screen '
      'without tracking another', () async {
    final controller = await opened();
    controller
      ..select(point)
      ..select(point);
    await until(() => controller.frames == 2);
    controller.remove(1);
    await until(() => controller.entries.length == 1);
    expect(backend.calls.last, 'remove 1');
    expect(controller.entries.single.id, 2);
    expect(controller.overlay, isNotNull);
    expect(controller.frames, 2);
    // Removed twice, the second call finds nothing to remove.
    controller
      ..remove(2)
      ..remove(2);
    await until(() => controller.entries.isEmpty);
    await until(() => controller.overlay == null);
    expect(backend.calls.where((call) => call == 'remove 2'), hasLength(1));
    expect(controller.frames, 2);
    await finish(controller);
  });

  test('an object the tracker lost is marked lost', () async {
    final controller = await opened();
    backend.lost.add(1);
    controller.select(point);
    await until(() => controller.frames == 1);
    expect(controller.entries.single.lost, isTrue);
    expect(controller.entries.single.share, 0);
    await finish(controller);
  });

  test('reset forgets the objects, resets the tracker and opens the clip '
      'again at its first frame', () async {
    final controller = await opened();
    controller
      ..select(point)
      ..play();
    await until(() => controller.done);
    expect(backend.timestamps, [0, 33, 67]);
    final resetting = controller.reset();
    expect(controller.loading, isTrue);
    expect(controller.entries, isEmpty);
    expect(controller.overlay, isNull);
    await resetting;
    expect(controller.error, isNull);
    expect(controller.loading, isFalse);
    expect(controller.done, isFalse);
    expect(controller.frames, 0);
    expect(controller.duplicates, 0);
    expect(controller.picture, isNotNull);
    expect(backend.calls.last, 'reset');
    expect(clip.calls.where((call) => call == 'open'), hasLength(2));
    expect(clip.calls.where((call) => call == 'close'), hasLength(1));
    // Ids and timestamps start over.
    controller.select(point);
    await until(() => controller.frames == 1);
    expect(backend.calls.sublist(backend.calls.length - 2), [
      'add 1',
      'track 0',
    ]);
    await finish(controller);
  });

  test('a reset drops the calls still waiting behind a frame', () async {
    final controller = await opened();
    backend.gate = Completer<void>();
    controller.select(point);
    await until(() => backend.calls.contains('track 0'));
    controller.select(point);
    final resetting = controller.reset();
    backend.gate!.complete();
    backend.gate = null;
    await resetting;
    expect(backend.calls, ['add 1', 'track 0', 'reset']);
    expect(controller.entries, isEmpty);
    expect(controller.overlay, isNull);
    expect(controller.frames, 0);
    await finish(controller);
  });

  test('a refused object is dropped and the reason shown', () async {
    final controller = await opened();
    backend.refuseAdd = const TaskException('No room for another object.');
    controller.select(point);
    await until(() => controller.failure != null);
    expect(controller.failure, contains('No room for another object.'));
    expect(controller.entries, isEmpty);
    expect(controller.frames, 0);
    expect(backend.calls, ['add 1']);
    // The next call clears the reason, and the first frame is still waiting.
    backend.refuseAdd = null;
    controller.select(point);
    await until(() => controller.frames == 1);
    expect(controller.failure, isNull);
    expect(controller.entries.single.id, 2);
    expect(backend.timestamps, [0]);
    await finish(controller);
  });

  test(
    'a failed frame pauses, keeps the objects and shows the reason',
    () async {
      final controller = await opened();
      controller.select(point);
      await until(() => controller.frames == 1);
      backend.failTrack = const TaskException('The graph stopped.');
      controller.play();
      await until(() => controller.failure != null);
      expect(controller.failure, contains('The graph stopped.'));
      expect(controller.playing, isFalse);
      expect(controller.error, isNull);
      expect(controller.entries.single.share, 0.25);
      expect(controller.frames, 1);
      // The frame that failed is not tried again: its timestamp is spent.
      backend.failTrack = null;
      controller.play();
      await until(() => controller.done);
      expect(backend.timestamps, [0, 33, 67]);
      expect(controller.frames, 2);
      await finish(controller);
    },
  );

  test('at most eight objects', () async {
    final controller = await opened();
    for (var i = 0; i < TrackerController.maxObjects + 1; i++) {
      controller.select(point);
    }
    expect(controller.entries, hasLength(TrackerController.maxObjects));
    expect(controller.canSelect, isFalse);
    Iterable<String> adds() =>
        backend.calls.where((call) => call.startsWith('add '));
    await until(() => adds().length == TrackerController.maxObjects);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(adds(), hasLength(TrackerController.maxObjects));
    // Each object tracked a frame while the clip had one, and the file was
    // not read past its end: three frames, then the null that ends it.
    expect(backend.timestamps, [0, 33, 67]);
    expect(controller.done, isTrue);
    expect(clip.calls.where((call) => call == 'next'), hasLength(5));
    expect(controller.entries.map((entry) => entry.share != null), [
      true,
      true,
      true,
      false,
      false,
      false,
      false,
      false,
    ]);
    await finish(controller);
  });

  test('no two objects tracked at once share a color', () async {
    // Long enough that the clip does not end, which would stop selections.
    clip.uninstall();
    clip = FakeClip([for (var i = 0; i < 40; i++) i * 40000])..install();
    final controller = await opened();
    for (var i = 0; i < TrackerController.maxObjects; i++) {
      controller.select(point);
    }
    Set<ui.Color> colors() => {
      for (final entry in controller.entries) entry.color,
    };
    expect(controller.entries.map((entry) => entry.slot), [
      0,
      1,
      2,
      3,
      4,
      5,
      6,
      7,
    ]);
    expect(colors(), trackColors.toSet());
    // The ninth id takes the color the removed object gave back, not the
    // first object's.
    controller.remove(2);
    await until(() => controller.entries.length == 7);
    controller.select(point);
    expect(controller.entries.last.id, 9);
    expect(controller.entries.last.slot, 1);
    expect(controller.entries, hasLength(TrackerController.maxObjects));
    expect(colors(), hasLength(TrackerController.maxObjects));
    // A refused object spends an id and gives its color back as well.
    controller.remove(1);
    await until(() => controller.entries.length == 7);
    backend.refuseAdd = const TaskException('No room for another object.');
    controller.select(point);
    await until(() => controller.failure != null);
    backend.refuseAdd = null;
    controller.select(point);
    expect(controller.entries.last.id, 11);
    expect(controller.entries.last.slot, 0);
    expect(colors(), hasLength(TrackerController.maxObjects));
    await finish(controller);
  });

  test('a tracked frame replaces the frame and the masks on screen and '
      'disposes the ones it replaces', () async {
    final controller = await opened();
    controller.select(point);
    await until(() => controller.frames == 1);
    // The first frame was on screen already: only its masks are new.
    final first = controller.picture!;
    final firstMasks = controller.overlay!;
    expect(pictures, [first]);
    controller.select(point);
    await until(() => controller.frames == 2);
    expect(pictures, hasLength(2));
    expect(controller.picture, same(pictures[1]));
    expect(controller.overlay, isNot(same(firstMasks)));
    expect(first.debugDisposed, isTrue);
    expect(firstMasks.debugDisposed, isTrue);
    expect(controller.picture!.debugDisposed, isFalse);
    expect(controller.overlay!.debugDisposed, isFalse);
    // Removing the objects replaces the masks and keeps the frame.
    final secondMasks = controller.overlay!;
    controller.remove(1);
    await until(() => controller.entries.length == 1);
    await until(() => !identical(controller.overlay, secondMasks));
    expect(secondMasks.debugDisposed, isTrue);
    expect(controller.overlay!.debugDisposed, isFalse);
    expect(controller.picture!.debugDisposed, isFalse);
    await finish(controller);
  });

  test('a reset during a later frame disposes that frame, the frame on '
      'screen and its masks, and shows a new first frame', () async {
    final controller = await opened();
    controller.select(point);
    await until(() => controller.frames == 1);
    final shown = controller.picture!;
    final masks = controller.overlay!;
    backend.gate = Completer<void>();
    controller.play();
    await until(() => backend.calls.contains('track 33'));
    // The second frame is decoded and with the tracker.
    expect(pictures, hasLength(2));
    final inFlight = pictures[1];
    expect(inFlight.debugDisposed, isFalse);
    final resetting = controller.reset();
    // The masks go at once; the frame stays until the new one is ready.
    expect(masks.debugDisposed, isTrue);
    expect(controller.overlay, isNull);
    expect(shown.debugDisposed, isFalse);
    backend.gate!.complete();
    backend.gate = null;
    await resetting;
    expect(backend.calls, ['add 1', 'track 0', 'track 33', 'reset']);
    expect(inFlight.debugDisposed, isTrue);
    expect(shown.debugDisposed, isTrue);
    expect(pictures, hasLength(3));
    expect(controller.picture, same(pictures[2]));
    expect(controller.picture!.debugDisposed, isFalse);
    expect(controller.overlay, isNull);
    expect(controller.frames, 0);
    expect(controller.entries, isEmpty);
    await finish(controller);
  });

  test('leaving during a later frame disposes that frame, the frame on '
      'screen and its masks once the frame has ended', () async {
    final controller = await opened();
    controller.select(point);
    await until(() => controller.frames == 1);
    final shown = controller.picture!;
    final masks = controller.overlay!;
    backend.gate = Completer<void>();
    controller.play();
    await until(() => backend.calls.contains('track 33'));
    final inFlight = pictures[1];
    // As the page leaves: dispose alone, which closes.
    controller.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(backend.calls, ['add 1', 'track 0', 'track 33']);
    expect(shown.debugDisposed, isFalse);
    expect(masks.debugDisposed, isFalse);
    expect(inFlight.debugDisposed, isFalse);
    backend.gate!.complete();
    await until(() => backend.calls.last == 'dispose');
    await until(() => shown.debugDisposed);
    expect(masks.debugDisposed, isTrue);
    expect(inFlight.debugDisposed, isTrue);
    expect(clip.calls.where((call) => call == 'close'), hasLength(1));
  });

  test('closing during a frame waits for it, drops its result and then '
      'disposes the tracker', () async {
    final controller = await opened();
    backend.gate = Completer<void>();
    controller.select(point);
    await until(() => backend.calls.contains('track 0'));
    final closing = controller.close();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(backend.calls, ['add 1', 'track 0']);
    backend.gate!.complete();
    await closing;
    expect(backend.calls, ['add 1', 'track 0', 'dispose']);
    expect(clip.calls.where((call) => call == 'close'), hasLength(1));
    expect(controller.frames, 0);
    expect(controller.entries.single.share, isNull);
    // Nothing reaches a closed controller.
    controller
      ..select(point)
      ..play()
      ..remove(1);
    await controller.reset();
    expect(backend.calls.last, 'dispose');
    controller.dispose();
  });

  test('closing while the task opens disposes it once it has opened', () async {
    final opening = Completer<MaskTracker>();
    final controller = controllerOn(() => opening.future);
    final open = controller.open();
    // Lets the open reach the task, which is still opening when the page
    // goes.
    await Future<void>.delayed(Duration.zero);
    final closing = controller.close();
    opening.complete(backend.tracker());
    await open;
    await closing;
    expect(backend.calls, ['dispose']);
    expect(clip.calls, isEmpty);
    expect(controller.picture, isNull);
    controller.dispose();
  });

  test('a task that does not open is shown, and reset tries again', () async {
    var attempts = 0;
    final controller = controllerOn(() async {
      if (attempts++ == 0) throw const TaskException('No such model.');
      return backend.tracker();
    });
    await controller.open();
    expect(controller.error, contains('No such model.'));
    expect(controller.loading, isFalse);
    expect(controller.canSelect, isFalse);
    expect(controller.canPlay, isFalse);
    expect(clip.calls, isEmpty);
    await controller.reset();
    expect(controller.error, isNull);
    expect(controller.picture, isNotNull);
    // The task was opened, not reset: there was none to reset.
    expect(backend.calls, isEmpty);
    await finish(controller);
  });

  test('a clip that does not open, or is stored rotated, is shown', () async {
    clip.refuseOpen = PlatformException(code: 'open', message: 'No video.');
    final controller = controllerOn(() async => backend.tracker());
    await controller.open();
    expect(controller.error, contains('No video.'));
    clip
      ..refuseOpen = null
      ..rotation = 90;
    await controller.reset();
    expect(controller.error, contains('rotated by 90 degrees'));
    expect(backend.timestamps, isEmpty);
    await finish(controller);
    expect(backend.calls.last, 'dispose');
  });
}
