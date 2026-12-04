@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:mediapipe_audio/mediapipe_audio.dart';
import 'package:test/test.dart';

final _model = 'models/${Uri.parse(AudioModels.phonon.url).pathSegments.last}';

/// speech.yaml names the models CI downloads, whose tests must not skip.
final _missing =
    File(_model).existsSync() ||
        (Platform.environment['MEDIAPIPE_REQUIRED_MODELS'] ?? '')
            .split(' ')
            .contains('phonon')
    ? null
    : 'No Phonon model at $_model; run dart tool/download_models.dart phonon.';

/// Three sentences with letters of two, three and four UTF-8 bytes, so a word
/// offset mapped from the wrong text, or as bytes, lands on another word.
const _text =
    'The café opened at nine. Its naïve owner said “bonjour” to everyone. '
    'Then 🎉 the music started.';

/// [_text] cut as a language model streams it: inside words and sentences.
const _pieces = [
  'The ca',
  'fé opened',
  ' at nine. Its na',
  'ïve owner said “bon',
  'jour” to every',
  'one. Then 🎉 the mus',
  'ic started.',
];

/// Many sentences, so many chunks.
const _manySentences =
    'This stream stops at its first chunk. The second sentence never comes. '
    'Neither does the third. The fourth stays silent too. So does the fifth. '
    'The sixth has nothing to say. The seventh is the same. The eighth as well.';

void main() {
  late TextToSpeech task;
  setUpAll(() async {
    if (_missing != null) return;
    task = await TextToSpeech.create(TextToSpeechOptions(modelPath: _model));
  });
  tearDownAll(() async {
    if (_missing == null) await task.dispose();
  });

  test('pieces pushed speak as the whole text does', skip: _missing, () async {
    final whole = await task.synthesizeStream(_text).toList();
    final speech = task.openStream();
    final chunks = speech.toList();
    for (final piece in _pieces) {
      speech.pushText(piece);
    }
    speech.finishInput();
    final pushed = await chunks;
    expect(pushed, isNotEmpty);
    expect(pushed.last.isFinal, isTrue);
    for (final (i, chunk) in pushed.indexed) {
      expect(chunk.chunkIndex, i);
      expect(chunk.sampleRateHz, whole.first.sampleRateHz);
    }
    expect(_words(pushed), _words(whole));
    expect(_samples(pushed), _samples(whole));
  });

  test('word timestamps index the text pushed', skip: _missing, () async {
    final speech = task.openStream(initialText: _pieces.first);
    final chunks = speech.toList();
    for (final piece in _pieces.skip(1)) {
      speech.pushText(piece);
    }
    speech.finishInput();
    final words = [for (final chunk in await chunks) ...chunk.wordTimestamps];
    expect(words.map((word) => word.word), [
      'The',
      'café',
      'opened',
      'at',
      'nine.',
      'Its',
      'naïve',
      'owner',
      'said',
      '“bonjour”',
      'to',
      'everyone.',
      'Then',
      '🎉',
      'the',
      'music',
      'started.',
    ]);
    for (final word in words) {
      expect(_text.substring(word.start, word.end), word.word);
    }
  });

  // The first sentence speaks in full while Google waits for more input;
  // the text pushed then reaches Google while the worker's read blocks.
  test(
    'a sentence speaks before the input finishes, and more text follows',
    skip: _missing,
    () async {
      final speech = task.openStream();
      final chunks = StreamIterator(speech);
      // A failed expectation must not leave the stream holding the task.
      addTearDown(chunks.cancel);
      const first = 'The first sentence is complete. The second ';
      const rest = 'one waits for its end. A third comes after it.';
      speech.pushText(first);
      final words = <WordTimestamp>[];
      while (!words.any((word) => word.word == 'complete.')) {
        expect(
          await chunks.moveNext().timeout(const Duration(seconds: 60)),
          isTrue,
        );
        words.addAll(chunks.current.wordTimestamps);
      }
      expect(
        words.map((word) => word.word).join(' '),
        'The first sentence is complete.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      speech.pushText(rest);
      speech.finishInput();
      while (await chunks.moveNext()) {
        words.addAll(chunks.current.wordTimestamps);
      }
      expect(words, hasLength(17));
      expect(words.last.word, 'it.');
      for (final word in words) {
        expect((first + rest).substring(word.start, word.end), word.word);
      }
    },
  );

  test(
    'text pushed before listening joins the initial text',
    skip: _missing,
    () async {
      final speech = task.openStream(initialText: 'Hello ');
      speech.pushText('there.');
      speech.finishInput();
      final chunks = await speech.toList();
      final words = [for (final chunk in chunks) ...chunk.wordTimestamps];
      expect(words.map((word) => word.word), ['Hello', 'there.']);
      expect(
        _samples(chunks),
        _samples(await task.synthesizeStream('Hello there.').toList()),
      );
    },
  );

  test(
    'cancelling stops the stream; later pushes are ignored',
    skip: _missing,
    () async {
      final speech = task.openStream();
      var received = 0;
      final cancelled = Stopwatch()..start();
      speech.pushText(_manySentences);
      await for (final _ in speech) {
        received++;
        break;
      }
      cancelled.stop();
      expect(received, 1);
      speech.pushText('Nobody hears this.');
      speech.finishInput();
      final whole = Stopwatch()..start();
      final all = await task.synthesizeStream(_manySentences).length;
      whole.stop();
      expect(all, greaterThan(8));
      expect(cancelled.elapsed, lessThan(whole.elapsed));
      // ignore: avoid_print
      print(
        'Cancelled at the first chunk in ${cancelled.elapsedMilliseconds} ms; '
        'the whole text, $all chunks, in ${whole.elapsedMilliseconds} ms',
      );
    },
  );

  test('input closes once finished', skip: _missing, () async {
    final speech = task.openStream();
    final chunks = speech.toList();
    speech.pushText('');
    speech.finishInput();
    speech.finishInput();
    expect(() => speech.pushText('Too late.'), throwsStateError);
    expect(await chunks, isEmpty);
  });

  test(
    'dispose finishes an open stream and waits for it',
    skip: _missing,
    () async {
      final other = await TextToSpeech.create(
        TextToSpeechOptions(modelPath: _model),
      );
      final speech = other.openStream(initialText: 'Hello there. And then');
      final chunks = speech.toList();
      // The worker is reading, waiting for more text, when dispose comes.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await other.dispose().timeout(const Duration(seconds: 60));
      final words = [for (final chunk in await chunks) ...chunk.wordTimestamps];
      expect(words.map((word) => word.word), [
        'Hello',
        'there.',
        'And',
        'then',
      ]);
      expect(other.openStream, throwsStateError);
    },
  );
}

List<String> _words(List<TextToSpeechResult> chunks) => [
  for (final chunk in chunks)
    for (final word in chunk.wordTimestamps)
      '${word.word} ${word.start}-${word.end} '
          '${word.startSeconds.toStringAsFixed(3)}',
];

List<double> _samples(List<TextToSpeechResult> chunks) => [
  for (final chunk in chunks) ...chunk.samples,
];
