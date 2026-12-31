import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';
import 'package:video_frames/video_frames.dart';

import '../live/operation_queue.dart';
import '../live/video_frame_image.dart';
import 'object_mask_overlay.dart';

/// One object the page tracks, as the frame on screen shows it.
@immutable
final class TrackedEntry {
  /// The object added under [id] and drawn in the color of [slot]; without
  /// a [share], no frame has been tracked with it yet.
  const TrackedEntry(
    this.id, {
    required this.slot,
    this.share,
    this.lost = false,
  });

  /// The id the object was added with: 1 for the first, counting up. An id
  /// is not used again until a reset, also after its object is removed or
  /// refused.
  final int id;

  /// Which of [trackColors] the object has: the lowest one free when it was
  /// added, so no two objects tracked at once share a color.
  final int slot;

  /// The object's color, for its mask and its row.
  ui.Color get color => trackColor(slot);

  /// The part of the frame the object's mask covers, from 0 to 1, or null
  /// until a frame has been tracked with the object.
  final double? share;

  /// Whether the tracker lost the object in the frame on screen: a negative
  /// score, as `TrackedObject.score` documents.
  final bool lost;
}

/// Steps a video file through one [MaskTracker]: the first frame shown
/// paused, objects added from a point or a box and removed again, and the
/// frames tracked in order with the file's own timestamps.
///
/// Every call to the tracker and every frame goes through one queue, so an
/// object added or removed while the file plays lands between two frames, in
/// the order the calls were made. While paused, adding an object tracks one
/// frame, since the tracker reports an object only with the next frame it
/// tracks; removing one takes it off the frame on screen without tracking
/// another.
///
/// `VideoFileController` is not used: it plays as soon as it opens, has no
/// step between frames and drives a `LiveTask`.
class TrackerController extends ChangeNotifier {
  /// Tracks the file at [path], named [name] on the status line, with the
  /// tracker [openTracker] opens.
  TrackerController({
    required this.openTracker,
    required this.path,
    required this.name,
    this.prepare = prepareFrame,
  });

  /// Converts a decoded frame for the task and the view: [prepareFrame],
  /// which tests wrap to see what becomes of each frame's image.
  final Future<PreparedFrame> Function(VideoFrame frame) prepare;

  /// The most objects the page tracks at once, one per color of
  /// [trackColors]. Google's limit with the EdgeTAM model is 15
  /// (packages/mediapipe-task-vision/tool/MASK_TRACKER.md).
  static const maxObjects = 8;

  /// Opens the task. The page passes `MaskTracker.create`; tests pass a
  /// tracker on a fake backend.
  final Future<MaskTracker> Function() openTracker;

  /// The file tracked, and the name the status line shows for it.
  final String path;
  final String name;

  MaskTracker? _tracker;
  VideoFileReader? _reader;

  /// The first frame, decoded and on screen but not tracked yet.
  ({VisionImage input, int timestamp})? _pending;

  /// The objects of the last tracked frame, less the ones removed since.
  List<TrackedObject> _objects = const [];

  bool _frameQueued = false;
  bool _closed = false;
  bool _disposed = false;
  int _generation = 0;
  int _nextId = 1;
  final _operations = OperationQueue();

  /// Opening the task and the file, or starting over.
  bool loading = true;

  /// Tracking frame after frame; false while paused or done.
  bool playing = false;

  /// The file's last frame has been tracked.
  bool done = false;

  /// Why the task or the file did not open; nothing is shown then.
  String? error;

  /// Why the last call to the tracker failed. The frame and the objects
  /// stay, and the next call clears it.
  String? failure;

  /// The frame on screen and its size.
  ui.Image? picture;
  ui.Size? frameSize;

  /// The objects' masks for [picture], each in its [trackColor], or null
  /// when the frame has none.
  ui.Image? overlay;

  /// The objects tracked, in the order they were added.
  List<TrackedEntry> entries = const [];

  /// Frames tracked so far.
  int frames = 0;

  /// Frames skipped because their timestamp, in whole milliseconds, repeated
  /// the one before; the tracker needs increasing timestamps.
  int duplicates = 0;

  /// The timestamp of the last frame decoded, in milliseconds.
  int? lastTimestamp;

  /// How many objects the tracker reported in the last frame tracked,
  /// whatever the page lists.
  int reported = 0;

  double _totalFrameMilliseconds = 0;

  /// Mean time per frame: conversion for the task and the view, the
  /// tracker's call, and the masks made into an image. The first frame is
  /// converted when the file opens, so its conversion is not in it.
  double get averageFrameMilliseconds =>
      frames == 0 ? 0 : _totalFrameMilliseconds / frames;

  /// Whether a tap or a drag adds an object now.
  bool get canSelect =>
      !_closed &&
      !loading &&
      !done &&
      error == null &&
      entries.length < maxObjects;

  /// Whether [play] starts the file now.
  bool get canPlay =>
      !_closed && !loading && !done && !playing && error == null;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Opens the task and the file and shows the first frame, paused.
  Future<void> open() => _load();

  /// Forgets every object and shows the first frame again, paused: the
  /// tracker is reset, which lets its timestamps start over, and the file is
  /// opened again. After a failed [open], opens the task again.
  Future<void> reset() {
    if (_closed) return Future.value();
    return _load();
  }

  Future<void> _load() {
    final generation = ++_generation;
    playing = false;
    loading = true;
    done = false;
    error = null;
    failure = null;
    entries = const [];
    _objects = const [];
    overlay?.dispose();
    overlay = null;
    _changed();
    return _operations.add(() async {
      if (generation != _generation) return;
      try {
        final reader = _reader;
        _reader = null;
        await reader?.close();
        // Kept before the generation is checked, so a page left while the
        // task opens still disposes it.
        if (_tracker case final tracker?) {
          await tracker.reset();
        } else {
          _tracker = await openTracker();
        }
        if (generation != _generation) return;
        _pending = null;
        _nextId = 1;
        frames = 0;
        duplicates = 0;
        lastTimestamp = null;
        reported = 0;
        _totalFrameMilliseconds = 0;
        final opened = _reader = await VideoFileReader.open(path);
        if (generation != _generation) return;
        // The tracker takes no rotation, so a clip stored on its side would
        // be tracked on its side.
        if (opened.rotationDegrees != 0) {
          throw StateError(
            '$name is stored rotated by ${opened.rotationDegrees} degrees; '
            'this page needs an upright clip.',
          );
        }
        final frame = await opened.next();
        if (generation != _generation) {
          if (frame != null) discardFrame(frame);
          return;
        }
        if (frame == null) throw StateError('$name has no frames.');
        final timestamp = (frame.timestampMicroseconds / 1000).round();
        final prepared = await prepare(frame);
        if (generation != _generation) {
          prepared.picture.dispose();
          return;
        }
        picture?.dispose();
        picture = prepared.picture;
        frameSize = ui.Size(frame.width.toDouble(), frame.height.toDouble());
        lastTimestamp = timestamp;
        _pending = (input: prepared.input, timestamp: timestamp);
        loading = false;
        _changed();
      } catch (problem) {
        if (generation == _generation) {
          error = '$problem';
          loading = false;
          _changed();
        }
      }
    });
  }

  /// Starts tracking the object [selection] chooses, under the next id. The
  /// tracker reports it with the next frame it tracks: the one after the
  /// frame in progress while playing, and one frame tracked for it now while
  /// paused.
  void select(ObjectSelection selection) {
    if (!canSelect) return;
    final generation = _generation;
    final id = _nextId++;
    final taken = {for (final entry in entries) entry.slot};
    var slot = 0;
    while (taken.contains(slot)) {
      slot++;
    }
    entries = [...entries, TrackedEntry(id, slot: slot)];
    failure = null;
    _changed();
    unawaited(
      _operations.add(() async {
        if (generation != _generation) return;
        try {
          await _tracker!.addObject(id, selection);
        } catch (problem) {
          if (generation == _generation) {
            entries = [
              for (final entry in entries)
                if (entry.id != id) entry,
            ];
            failure = '$problem';
            _changed();
          }
          return;
        }
        if (generation != _generation || playing) return;
        await _trackFrame(generation);
      }),
    );
  }

  /// Stops tracking the object [id] and takes its mask off the frame on
  /// screen.
  void remove(int id) {
    if (_closed || loading || error != null) return;
    final generation = _generation;
    unawaited(
      _operations.add(() async {
        if (generation != _generation) return;
        if (!entries.any((entry) => entry.id == id)) return;
        try {
          await _tracker!.removeObject(id);
        } catch (problem) {
          if (generation == _generation) {
            failure = '$problem';
            _changed();
          }
          return;
        }
        if (generation != _generation) return;
        failure = null;
        entries = [
          for (final entry in entries)
            if (entry.id != id) entry,
        ];
        _objects = [
          for (final object in _objects)
            if (object.id != id) object,
        ];
        final remaining = await _overlayFor(_objects);
        if (generation != _generation) {
          remaining?.dispose();
          return;
        }
        overlay?.dispose();
        overlay = remaining;
        _changed();
      }),
    );
  }

  /// Tracks frame after frame until [pause], the last frame or a failure.
  /// With no object the frames are tracked all the same, and the tracker
  /// reports none.
  void play() {
    if (!canPlay) return;
    playing = true;
    failure = null;
    _changed();
    _queueFrame(_generation);
  }

  /// Stops after the frame in progress.
  void pause() {
    if (!playing) return;
    playing = false;
    _changed();
  }

  /// Queues one frame, which queues the next while the file plays: calls
  /// made in the meantime run between the two.
  void _queueFrame(int generation) {
    if (_frameQueued) return;
    _frameQueued = true;
    unawaited(
      _operations.add(() async {
        _frameQueued = false;
        if (!playing || generation != _generation) return;
        await _trackFrame(generation);
        if (playing && generation == _generation) _queueFrame(generation);
      }),
    );
  }

  /// Tracks the first frame if it is still waiting, else the file's next
  /// frame, and shows the frame with its masks.
  Future<void> _trackFrame(int generation) async {
    // An object added just before the last frame finds none left for it,
    // and the file is not read past its end.
    if (done) return;
    try {
      var next = _pending;
      _pending = null;
      // Null for the first frame, which is on screen already.
      ui.Image? decoded;
      final clock = Stopwatch()..start();
      while (next == null) {
        final frame = await _reader!.next();
        if (generation != _generation) {
          if (frame != null) discardFrame(frame);
          return;
        }
        if (frame == null) {
          done = true;
          playing = false;
          _changed();
          return;
        }
        final timestamp = (frame.timestampMicroseconds / 1000).round();
        if (lastTimestamp case final last? when timestamp <= last) {
          duplicates++;
          discardFrame(frame);
          continue;
        }
        lastTimestamp = timestamp;
        // A skipped frame's decoding is not this frame's time.
        clock.reset();
        final prepared = await prepare(frame);
        if (generation != _generation) {
          prepared.picture.dispose();
          return;
        }
        decoded = prepared.picture;
        next = (input: prepared.input, timestamp: timestamp);
      }
      ui.Image? masks;
      try {
        final result = await _tracker!.trackForVideo(
          next.input,
          timestampMilliseconds: next.timestamp,
        );
        if (generation != _generation) {
          decoded?.dispose();
          return;
        }
        masks = await _overlayFor(result.objects);
        clock.stop();
        if (generation != _generation) {
          decoded?.dispose();
          masks?.dispose();
          return;
        }
        _objects = result.objects;
        reported = result.objects.length;
      } catch (_) {
        decoded?.dispose();
        rethrow;
      }
      if (decoded != null) {
        picture?.dispose();
        picture = decoded;
      }
      overlay?.dispose();
      overlay = masks;
      // An object added after this frame was submitted is not in its result
      // and stays as it is.
      entries = [for (final entry in entries) _entryFor(entry) ?? entry];
      frames++;
      _totalFrameMilliseconds += clock.elapsedMicroseconds / 1000;
      _changed();
    } catch (problem) {
      if (generation == _generation) {
        failure = '$problem';
        playing = false;
        _changed();
      }
    }
  }

  TrackedEntry? _entryFor(TrackedEntry entry) {
    for (final object in _objects) {
      if (object.id != entry.id) continue;
      final mask = object.mask;
      return TrackedEntry(
        entry.id,
        slot: entry.slot,
        share: mask == null
            ? 0
            : objectPixels(mask) / (mask.width * mask.height),
        lost: object.score < 0,
      );
    }
    return null;
  }

  /// The masks of [objects] as one image, or null when none has a mask. An
  /// object the tracker reports that the page does not list is drawn too, in
  /// a color of its id, so that it shows.
  Future<ui.Image?> _overlayFor(List<TrackedObject> objects) {
    final slots = {for (final entry in entries) entry.id: entry.slot};
    final layers = <ObjectMaskLayer>[
      for (final object in objects)
        if (object.mask case final mask?)
          (mask: mask, color: trackColor(slots[object.id] ?? object.id - 1)),
    ];
    if (layers.isEmpty) return Future.value();
    final width = layers.first.mask.width;
    final height = layers.first.mask.height;
    final image = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      objectMasksRgba(width, height, layers),
      width,
      height,
      ui.PixelFormat.rgba8888,
      image.complete,
    );
    return image.future;
  }

  /// Stops, then closes the file and disposes the tracker once the call in
  /// progress has ended: `MaskTracker.dispose` waits for work it has
  /// accepted, and nothing is queued behind this.
  Future<void> close() {
    _closed = true;
    _generation++;
    playing = false;
    loading = false;
    return _operations.add(() async {
      final reader = _reader;
      final tracker = _tracker;
      _reader = null;
      _tracker = null;
      _pending = null;
      try {
        await reader?.close();
      } finally {
        await tracker?.dispose();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(
      close()
          .then<void>(
            (_) {},
            onError: (Object problem) {
              debugPrint('Mask Tracker: closing failed: $problem');
            },
          )
          .whenComplete(() {
            picture?.dispose();
            overlay?.dispose();
          }),
    );
    super.dispose();
  }
}
