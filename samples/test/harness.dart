// Runs the docs' samples on the host against Google's models, which
// `dart run mediapipe_core:bundle_models` bundles from pubspec.yaml.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_audio/mediapipe_audio.dart' show decodeWav;

/// The repo's checked-in inputs, from samples/.
const visionFixtures = '../packages/mediapipe-task-vision/test/fixtures';
const audioFixtures = '../packages/mediapipe-task-audio/test/fixtures';
const gallery = '../gallery/samples';

/// A close-up portrait with one face.
const facePhoto = '$visionFixtures/face_detection/landmark-ex1.jpg';

/// A right hand giving a thumbs-up.
const thumbUpPhoto = '$visionFixtures/landmark_tasks/thumb_up.jpg';

/// One person standing, whole body in view.
const posePhoto = '$visionFixtures/landmark_tasks/pose.jpg';

/// A dog on grass.
const dogPhoto = '$gallery/dog.jpg';

/// A cat.
const catPhoto = '$gallery/cat.png';

/// "Send a text to Mike, I'll be home late tomorrow." at 16 kHz.
const speechClip = '$audioFixtures/speech_16000_hz_mono.wav';

/// What Google's transcriber hears in [speechClip].
const speechText = "Send a text to Mike, I'll be home late tomorrow.";

/// Pixels decoded to RGBA.
typedef Rgba = ({Uint8List rgba, int width, int height});

/// Sets up what a sample needs from Flutter on the host: the binding, for
/// the bundled models, and an app support directory, where the model store
/// keeps its copies. [support] defaults to one folder all test files share,
/// so each model is copied once; the store locks each model while copying.
Directory setUpSamples({Directory? support}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  final directory =
      support ??
      (Directory('build/sample_support')..createSync(recursive: true));
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => directory.absolute.path,
      );
  return directory;
}

/// Runs [body] and returns what it printed, line by line, as well as
/// printing it.
Future<List<String>> capturePrints(Future<void> Function() body) async {
  final lines = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        lines.addAll(line.split('\n'));
        parent.print(zone, line);
      },
    ),
  );
  return lines;
}

/// Decodes the image at [path] with Flutter's codecs.
Future<Rgba> decodeImage(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixels = (
    rgba: data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
  image.dispose();
  codec.dispose();
  return pixels;
}

/// Reads a raw RGB fixture of [width] by [height] pixels.
Uint8List readRgb(String path, int width, int height) {
  final rgb = File(path).readAsBytesSync();
  expect(rgb.length, width * height * 3, reason: path);
  return rgb;
}

/// [rgb] with an opaque alpha byte after each pixel.
Uint8List rgbToRgba(Uint8List rgb) {
  final rgba = Uint8List(rgb.length ~/ 3 * 4);
  for (var i = 0, j = 0; i < rgb.length; i += 3, j += 4) {
    rgba[j] = rgb[i];
    rgba[j + 1] = rgb[i + 1];
    rgba[j + 2] = rgb[i + 2];
    rgba[j + 3] = 255;
  }
  return rgba;
}

/// [count] video frames of [image], [stepMs] apart, delivered as a camera
/// or a decoder delivers them, one at a time.
Stream<({Uint8List rgba, int width, int height, int milliseconds})> frames(
  Rgba image, {
  int count = 3,
  int stepMs = 33,
}) async* {
  for (var i = 0; i < count; i++) {
    await Future<void>.delayed(Duration.zero);
    yield (
      rgba: image.rgba,
      width: image.width,
      height: image.height,
      milliseconds: i * stepMs,
    );
  }
}

/// The samples of a mono WAV file, decoded as the samples decode them.
Float32List wavSamples(String path) =>
    decodeWav(File(path).readAsBytesSync()).samples;

/// [samples] cut into blocks of [size], as a microphone delivers them.
Stream<Float32List> blocks(Float32List samples, {int size = 16000}) async* {
  for (var start = 0; start < samples.length; start += size) {
    await Future<void>.delayed(Duration.zero);
    final end = start + size < samples.length ? start + size : samples.length;
    yield Float32List.sublistView(samples, start, end);
  }
}

/// The number in [line] after [label], such as 0.93 in "confidence 0.93".
double numberAfter(String line, String label) {
  final match = RegExp(
    '${RegExp.escape(label)}\\s*(-?[0-9.]+(?:e-?[0-9]+)?)',
  ).firstMatch(line);
  if (match == null) fail('No number after "$label" in "$line"');
  return double.parse(match.group(1)!);
}

/// The lowercase words of a transcript, without punctuation.
List<String> words(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^a-z' ]"), ' ')
    .split(' ')
    .where((word) => word.isNotEmpty)
    .toList();

/// The photo at [path], scaled to [width] and encoded again as PNG: the same
/// picture in different bytes.
Future<Uint8List> resizedPng(String path, int width) async {
  final codec = await ui.instantiateImageCodec(
    File(path).readAsBytesSync(),
    targetWidth: width,
  );
  final image = (await codec.getNextFrame()).image;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  codec.dispose();
  return png!.buffer.asUint8List();
}
