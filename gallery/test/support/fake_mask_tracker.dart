import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:mediapipe_vision/platform_interface.dart';

/// A Mask Tracker backend that records every call in order and answers each
/// frame with one object per id added: a two by two mask with one pixel on
/// the object, or an empty one and a negative score for an id in [lost].
final class FakeMaskTracker implements MaskTrackerBackend {
  /// Every call, as `add 1`, `remove 1`, `reset`, `track 33` or `dispose`.
  final calls = <String>[];

  /// The selection each object was added with, by id.
  final selections = <int, ObjectSelection>{};

  /// Ids reported as lost.
  final lost = <int>{};

  /// When set, the next frame waits for it.
  Completer<void>? gate;

  /// When set, adding an object or tracking a frame throws it.
  Object? refuseAdd;
  Object? failTrack;

  final _ids = <int>[];

  /// A tracker on this backend, as the page's opener returns one.
  MaskTracker tracker() => MaskTracker.onBackend(this, Delegate.cpu);

  /// The timestamps of the frames tracked, in order.
  List<int> get timestamps => [
    for (final call in calls)
      if (call.startsWith('track ')) int.parse(call.substring(6)),
  ];

  @override
  Future<void> addObject(int id, ObjectSelection selection) async {
    calls.add('add $id');
    if (refuseAdd case final refusal?) throw refusal;
    selections[id] = selection;
    _ids.add(id);
  }

  @override
  Future<void> removeObject(int id) async {
    calls.add('remove $id');
    _ids.remove(id);
  }

  @override
  Future<void> reset() async {
    calls.add('reset');
    _ids.clear();
  }

  @override
  Future<MaskTrackerResult> trackForVideo(
    VisionImage image,
    int timestampMilliseconds,
  ) async {
    calls.add('track $timestampMilliseconds');
    final ids = [..._ids];
    await gate?.future;
    if (failTrack case final failure?) throw failure;
    return MaskTrackerResult(
      objects: [
        for (final id in ids)
          TrackedObject(
            id: id,
            score: lost.contains(id) ? -1 : 1,
            iouPrediction: 0.9,
            boundingBox: lost.contains(id)
                ? const RectF(left: 0, top: 0, right: 0, bottom: 0)
                : const RectF(left: 0, top: 0, right: 0.5, bottom: 0.5),
            mask: ObjectMask(
              width: 2,
              height: 2,
              values: Uint8List.fromList([
                if (lost.contains(id)) 0 else 255,
                0,
                0,
                0,
              ]),
            ),
          ),
      ],
      imageWidth: 2,
      imageHeight: 2,
      timestampMilliseconds: timestampMilliseconds,
    );
  }

  @override
  Future<void> dispose() async => calls.add('dispose');

  @override
  Future<void> addObjectFromStrokes(int id, StrokeSelection strokes) =>
      throw UnimplementedError();

  @override
  Future<void> updateObject(int id, ObjectSelection selection) =>
      throw UnimplementedError();

  @override
  Future<void> updateObjectFromStrokes(int id, StrokeSelection strokes) =>
      throw UnimplementedError();

  @override
  Future<bool> supportsStrokes() => throw UnimplementedError();
}

/// The `video_frames` plugin, answered from Dart: a clip of two by two BGRA
/// frames at [timestamps], in microseconds, that starts over each time it is
/// opened.
final class FakeClip {
  /// 33.333 and 33.4 ms both round to 33, so the third frame repeats the
  /// second's timestamp.
  FakeClip([this.timestamps = const [0, 33333, 33400, 66667]]);

  final List<int> timestamps;

  /// The plugin's methods called, in order.
  final calls = <String>[];

  /// The clockwise turn the file declares.
  int rotation = 0;

  /// When set, opening the file fails with it.
  PlatformException? refuseOpen;

  int _next = 0;

  static const _channel = MethodChannel('video_frames');

  /// Answers the plugin's channel until [uninstall].
  void install() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'open':
            if (refuseOpen case final refusal?) throw refusal;
            _next = 0;
            return {
              'id': 1,
              'width': 2,
              'height': 2,
              'rotation': rotation,
              'durationUs': 100000,
              'frameRate': 30.0,
            };
          case 'next':
            if (_next == timestamps.length) return null;
            return {
              'timestampUs': timestamps[_next++],
              'width': 2,
              'height': 2,
              'layout': 'bgra',
              'planes': [
                [Uint8List(16), 8, 4],
              ],
            };
        }
        return null;
      });

  void uninstall() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null);
}
