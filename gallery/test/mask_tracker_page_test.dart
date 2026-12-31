import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediapipe_gallery/catalog.dart';
import 'package:mediapipe_gallery/main.dart';
import 'package:mediapipe_gallery/mask_tracker_page.dart';
import 'package:mediapipe_gallery/track/object_mask_overlay.dart';
import 'package:mediapipe_gallery/ui/components.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import 'support/fake_mask_tracker.dart';

/// The Mask Tracker page over a fake tracker and a fake clip of two by two
/// frames: what a tap, a drag and each button ask of the tracker, and what
/// the page shows for the answers. Needs no model and no native library.
void main() {
  const platform = TaskPlatform(
    operatingSystem: 'macos',
    architecture: 'arm64',
    version: '15.0',
  );
  late FakeMaskTracker backend;
  late FakeClip clip;

  setUp(() {
    backend = FakeMaskTracker();
    clip = FakeClip()..install();
  });

  tearDown(() => clip.uninstall());

  /// Pumps real time until [done]: the page decodes its frames and masks
  /// off the test clock.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 400; i++) {
      await tester.pump();
      if (done()) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    fail('The Mask Tracker page did not reach the expected state.');
  }

  final canvas = find.byKey(const ValueKey('track-canvas'));
  final overlay = find.byKey(const ValueKey('track-overlay'));

  FeedButton button(WidgetTester tester, String tooltip) =>
      tester.widget<FeedButton>(
        find.byWidgetPredicate(
          (widget) => widget is FeedButton && widget.tooltip == tooltip,
        ),
      );

  List<String> status(WidgetTester tester) =>
      tester.widget<FeedStatus>(find.byType(FeedStatus)).parts;

  String stateOf(WidgetTester tester, int id) =>
      tester.widget<Text>(find.byKey(ValueKey('track-object-$id-state'))).data!;

  // A point of the frame, 0 to 1 each way, on the screen.
  Offset at(WidgetTester tester, double x, double y) {
    final rect = tester.getRect(canvas);
    return rect.topLeft + Offset(rect.width * x, rect.height * y);
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Future<MaskTracker> Function()? openTracker,
  }) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final task = supportedTasks(platform, {'mask_tracker'}).single;
    await tester.pumpWidget(
      MaterialApp(
        home: MaskTrackerPage(
          task: task,
          assets: GalleryAssets(Directory('/clips'), const {
            'tasks': ['mask_tracker'],
          }),
          openTracker: openTracker ?? () async => backend.tracker(),
        ),
      ),
    );
  }

  /// The page with the clip's first frame shown, paused.
  Future<void> openPage(WidgetTester tester) async {
    await pumpPage(tester);
    await until(
      tester,
      () =>
          canvas.evaluate().isNotEmpty &&
          button(tester, 'Play').onPressed != null,
    );
  }

  /// Ends the page and waits for it to release the clip and the tracker
  /// before the mocked channel goes away.
  Future<void> closePage(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await until(tester, () => backend.calls.lastOrNull == 'dispose');
  }

  testWidgets('opens paused on the first frame of the bundled clip', (
    tester,
  ) async {
    await openPage(tester);
    expect(clip.calls, ['open', 'next']);
    expect(backend.calls, isEmpty);
    expect(status(tester), ['scene.mp4', '0 frames', '0 objects']);
    expect(tester.widget<FeedStatus>(find.byType(FeedStatus)).delegate, 'CPU');
    expect(overlay, findsNothing);
    expect(find.byTooltip('Pause'), findsNothing);
    expect(
      find.text('Tap an object, or drag a box around it, to track it.'),
      findsOneWidget,
    );
    expect(find.text('edgetam_S512_m2_fp16.task'), findsWidgets);
    await closePage(tester);
    expect(clip.calls.last, 'close');
  });

  testWidgets('a tap adds the object under it and tracks the first frame', (
    tester,
  ) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.25, 0.75));
    await until(tester, () => overlay.evaluate().isNotEmpty);
    expect(backend.calls, ['add 1', 'track 0']);
    final selection = backend.selections[1]!;
    expect(selection.box, isNull);
    expect(selection.negativePoints, isEmpty);
    expect(selection.positivePoints.single.x, closeTo(0.25, 0.01));
    expect(selection.positivePoints.single.y, closeTo(0.75, 0.01));
    expect(find.text('Object 1'), findsOneWidget);
    expect(stateOf(tester, 1), '25.0% of the frame');
    expect(status(tester).sublist(0, 3), ['scene.mp4', '1 frame', '1 object']);
    expect(status(tester)[3], '1 in the last result');
    expect(status(tester)[4], matches(RegExp(r'^\d+\.\d ms per frame$')));
    await closePage(tester);
  });

  testWidgets('a drag adds the object in its box and tracks the next frame', (
    tester,
  ) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.5, 0.5));
    await until(tester, () => status(tester).contains('1 frame'));
    final size = tester.getSize(canvas);
    // Up and to the left, so the box is ordered from the drag's far corner.
    await tester.timedDragFrom(
      at(tester, 0.8, 0.9),
      Offset(-size.width * 0.6, -size.height * 0.5),
      const Duration(milliseconds: 300),
    );
    await until(tester, () => status(tester).contains('2 frames'));
    expect(backend.calls, ['add 1', 'track 0', 'add 2', 'track 33']);
    final selection = backend.selections[2]!;
    expect(selection.positivePoints, isEmpty);
    expect(selection.box!.left, closeTo(0.2, 0.02));
    expect(selection.box!.top, closeTo(0.4, 0.02));
    expect(selection.box!.right, closeTo(0.8, 0.02));
    expect(selection.box!.bottom, closeTo(0.9, 0.02));
    expect(stateOf(tester, 2), '25.0% of the frame');
    expect(status(tester), contains('2 objects'));
    await closePage(tester);
  });

  testWidgets('a drag along one line is taken as a point where it began', (
    tester,
  ) async {
    await openPage(tester);
    final size = tester.getSize(canvas);
    await tester.timedDragFrom(
      at(tester, 0.2, 0.5),
      Offset(size.width * 0.6, 0),
      const Duration(milliseconds: 300),
    );
    await until(tester, () => backend.selections.isNotEmpty);
    final selection = backend.selections[1]!;
    expect(selection.box, isNull);
    expect(selection.positivePoints.single.x, closeTo(0.2, 0.02));
    expect(selection.positivePoints.single.y, closeTo(0.5, 0.02));
    await closePage(tester);
  });

  testWidgets('Play tracks the clip to its end, which only Reset leaves', (
    tester,
  ) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.5, 0.5));
    await until(tester, () => status(tester).contains('1 frame'));
    await tester.tap(find.byTooltip('Play'));
    await until(tester, () => status(tester).contains('3 frames done'));
    expect(backend.timestamps, [0, 33, 67]);
    expect(status(tester), contains('1 repeated'));
    expect(button(tester, 'Play').onPressed, isNull);
    expect(
      find.text('The clip has ended. Reset to start again.'),
      findsOneWidget,
    );
    // A finished clip takes no new object.
    await tester.tapAt(at(tester, 0.2, 0.2));
    await tester.pump();
    expect(find.text('Object 2'), findsNothing);
    expect(backend.calls.where((call) => call.startsWith('add ')), ['add 1']);

    await tester.tap(find.byTooltip('Reset'));
    await until(
      tester,
      () =>
          button(tester, 'Play').onPressed != null &&
          status(tester).contains('0 frames'),
    );
    expect(backend.calls.last, 'reset');
    expect(find.text('Object 1'), findsNothing);
    expect(overlay, findsNothing);
    expect(status(tester), ['scene.mp4', '0 frames', '0 objects']);
    await closePage(tester);
  });

  testWidgets('Pause shows while playing and stops after the frame in '
      'progress', (tester) async {
    await openPage(tester);
    backend.gate = Completer<void>();
    await tester.tap(find.byTooltip('Play'));
    await until(tester, () => backend.calls.isNotEmpty);
    await tester.pump();
    expect(find.byTooltip('Play'), findsNothing);
    await tester.tap(find.byTooltip('Pause'));
    backend.gate!.complete();
    backend.gate = null;
    await until(tester, () => status(tester).contains('1 frame'));
    expect(button(tester, 'Play').onPressed, isNotNull);
    expect(backend.timestamps, [0]);
    await closePage(tester);
  });

  testWidgets('Remove stops tracking one object and keeps the others', (
    tester,
  ) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.3, 0.3));
    await tester.tapAt(at(tester, 0.7, 0.7));
    await until(tester, () => status(tester).contains('2 frames'));
    expect(find.text('Object 1'), findsOneWidget);
    expect(find.text('Object 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove object 1'));
    await until(tester, () => find.text('Object 1').evaluate().isEmpty);
    expect(backend.calls.last, 'remove 1');
    expect(find.text('Object 2'), findsOneWidget);
    expect(overlay, findsOneWidget);
    // No frame was spent on it.
    expect(status(tester), contains('2 frames'));
    expect(status(tester), contains('1 object'));
    await closePage(tester);
  });

  testWidgets('each object has a color of its own, on its row', (tester) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.3, 0.3));
    await tester.tapAt(at(tester, 0.7, 0.7));
    await until(tester, () => status(tester).contains('2 frames'));
    Color? dot(int id) => tester
        .widget<StatusDot>(
          find.descendant(
            of: find.byKey(ValueKey('track-object-$id')),
            matching: find.byType(StatusDot),
          ),
        )
        .color;
    expect(dot(1), trackColor(0));
    expect(dot(2), trackColor(1));
    await closePage(tester);
  });

  testWidgets('a box being dragged goes when the clip ends under it', (
    tester,
  ) async {
    await openPage(tester);
    final box = find.byKey(const ValueKey('track-box'));
    // The clip plays, held at its first frame, while the drag begins.
    backend.gate = Completer<void>();
    await tester.tap(find.byTooltip('Play'));
    await until(tester, () => backend.timestamps.length == 1);
    final size = tester.getSize(canvas);
    final drag = await tester.startGesture(at(tester, 0.2, 0.2));
    await drag.moveBy(Offset(size.width * 0.3, size.height * 0.3));
    await drag.moveBy(Offset(size.width * 0.2, size.height * 0.2));
    await tester.pump();
    expect(box, findsOneWidget);
    backend.gate!.complete();
    backend.gate = null;
    await until(tester, () => status(tester).contains('3 frames done'));
    expect(box, findsNothing);
    await drag.up();
    await tester.pump();
    expect(backend.selections, isEmpty);
    expect(tester.takeException(), isNull);
    await closePage(tester);
  });

  testWidgets('leaving while a later frame is with the tracker ends '
      'cleanly', (tester) async {
    await openPage(tester);
    await tester.tapAt(at(tester, 0.5, 0.5));
    await until(tester, () => status(tester).contains('1 frame'));
    backend.gate = Completer<void>();
    await tester.tap(find.byTooltip('Play'));
    await until(tester, () => backend.calls.contains('track 33'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(backend.calls.last, 'track 33');
    backend.gate!.complete();
    await until(tester, () => backend.calls.last == 'dispose');
    expect(clip.calls.last, 'close');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a lost object says so', (tester) async {
    await openPage(tester);
    backend.lost.add(1);
    await tester.tapAt(at(tester, 0.5, 0.5));
    await until(tester, () => status(tester).contains('1 frame'));
    expect(stateOf(tester, 1), 'Lost');
    await closePage(tester);
  });

  testWidgets('a refused call shows over the frame, which stays', (
    tester,
  ) async {
    await openPage(tester);
    backend.refuseAdd = const TaskException('No room for another object.');
    await tester.tapAt(at(tester, 0.5, 0.5));
    final failure = find.byKey(const ValueKey('track-failure'));
    await until(tester, () => failure.evaluate().isNotEmpty);
    expect(
      tester.widget<Text>(failure).data,
      contains('No room for another object.'),
    );
    expect(canvas, findsOneWidget);
    expect(find.text('Object 1'), findsNothing);
    backend.refuseAdd = null;
    await tester.tapAt(at(tester, 0.5, 0.5));
    await until(tester, () => status(tester).contains('1 frame'));
    expect(failure, findsNothing);
    await closePage(tester);
  });

  testWidgets('a task that does not open shows why, and Reset tries again', (
    tester,
  ) async {
    var attempts = 0;
    await pumpPage(
      tester,
      openTracker: () async {
        if (attempts++ == 0) throw const TaskException('No such model.');
        return backend.tracker();
      },
    );
    final error = find.byKey(const ValueKey('track-error'));
    await until(tester, () => error.evaluate().isNotEmpty);
    expect(tester.widget<Text>(error).data, contains('No such model.'));
    expect(canvas, findsNothing);
    expect(button(tester, 'Play').onPressed, isNull);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Reset'));
    await until(tester, () => canvas.evaluate().isNotEmpty);
    expect(error, findsNothing);
    await closePage(tester);
  });
}
