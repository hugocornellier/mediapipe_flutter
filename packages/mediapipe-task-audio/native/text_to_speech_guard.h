// Copyright 2026. Licensed under Apache-2.0 (see the repository LICENSE).
#ifndef MEDIAPIPE_FLUTTER_TEXT_TO_SPEECH_GUARD_H_
#define MEDIAPIPE_FLUTTER_TEXT_TO_SPEECH_GUARD_H_

#include <stdbool.h>
#include <stdint.h>

#include "audio_stream_bridge.h"

// Lets the calling isolate cancel Google's Text to Speech while its worker
// isolate, which owns the handles, runs a request on them. The worker
// publishes a handle while a request uses it and withdraws it before Google
// frees it; the caller only reaches Google through the guard, with its lock,
// so it never touches a handle Google has closed.
//
// Requests carry increasing numbers from the caller. A cancel covers every
// request numbered up to the one it names, whether running or waiting.
typedef struct MpFlutterTtsGuard MpFlutterTtsGuard;

// MpTextToSpeechCancel and MpTextToSpeechStreamCancel, which live in Google's
// library rather than this one.
typedef void (*MpFlutterTtsCancel)(void* handle);

// Null when out of memory.
MP_FLUTTER_EXPORT MpFlutterTtsGuard* MpFlutterTtsGuardNew(
    MpFlutterTtsCancel cancel, MpFlutterTtsCancel stream_cancel);

// Once nothing calls the guard any more: after the worker has exited.
MP_FLUTTER_EXPORT void MpFlutterTtsGuardFree(MpFlutterTtsGuard* guard);

// The worker starts [request] on [tts]: false, publishing nothing, when a
// cancel already covers it.
MP_FLUTTER_EXPORT bool MpFlutterTtsGuardBegin(MpFlutterTtsGuard* guard, int64_t request,
                                             void* tts);

// The worker publishes the running request's stream, cancelling it at once if
// a cancel came while it was starting, or withdraws it with null before
// closing it.
MP_FLUTTER_EXPORT void MpFlutterTtsGuardSetStream(MpFlutterTtsGuard* guard, void* stream);

// The worker ends the running request, withdrawing its handles: true when a
// cancel covered it.
MP_FLUTTER_EXPORT bool MpFlutterTtsGuardEnd(MpFlutterTtsGuard* guard);

// The caller cancels every request numbered up to [through].
MP_FLUTTER_EXPORT void MpFlutterTtsGuardCancel(MpFlutterTtsGuard* guard, int64_t through);

// The caller cancels the stream of [request] if it is the one running.
MP_FLUTTER_EXPORT void MpFlutterTtsGuardCancelStream(MpFlutterTtsGuard* guard,
                                                     int64_t request);

// Text the calling isolate pushes into a stream its worker reads, for
// Google's incremental input (MpTextToSpeechStartStream with finish_input
// false): Google's push and finish run on the calling isolate's thread while
// the worker's read waits for text on its own, as Google's header allows.
// Text pushed before the worker opens the stream waits here, in order, and
// the worker hands it to Google when it publishes the stream. The worker
// withdraws the stream under the lock before closing it, so a push never
// reaches a closed stream; one after that reports
// kMpFlutterTtsInputClosed.
typedef struct MpFlutterTtsInput MpFlutterTtsInput;

// MpTextToSpeechStreamPushText and MpTextToSpeechStreamFinishInput, which
// live in Google's library rather than this one.
typedef int (*MpFlutterTtsPushText)(void* stream, const char* text, char** error);
typedef int (*MpFlutterTtsFinishInput)(void* stream, char** error);

// Returned in place of Google's status once the worker has withdrawn the
// stream; Google's statuses are never negative.
#define kMpFlutterTtsInputClosed (-1)

// Null when out of memory.
MP_FLUTTER_EXPORT MpFlutterTtsInput* MpFlutterTtsInputNew(MpFlutterTtsPushText push,
                                                         MpFlutterTtsFinishInput finish);
// Once nothing calls the input any more: after the worker has withdrawn the
// stream, or when no worker ever received it.
MP_FLUTTER_EXPORT void MpFlutterTtsInputFree(MpFlutterTtsInput* input);
// The caller appends [text]: Google's status when the stream is open, 0 when
// the text waits for it, or kMpFlutterTtsInputClosed. Google's message, if
// any, goes to [error], for MpTextToSpeechFreeError; out of memory reports
// kMpFlutterTtsInputNoMemory.
#define kMpFlutterTtsInputNoMemory (-2)
MP_FLUTTER_EXPORT int MpFlutterTtsInputPush(MpFlutterTtsInput* input, const char* text,
                                           char** error);
// The caller ends the input, as MpFlutterTtsInputPush reports.
MP_FLUTTER_EXPORT int MpFlutterTtsInputFinish(MpFlutterTtsInput* input, char** error);
// The worker publishes [stream] after handing Google the text that waited,
// and the finish if one came: Google's first failing status, with its
// message in [error], leaving the stream unpublished, or 0.
MP_FLUTTER_EXPORT int MpFlutterTtsInputAttach(MpFlutterTtsInput* input, void* stream,
                                             char** error);
// The worker withdraws the stream before closing it; later pushes and
// finishes report kMpFlutterTtsInputClosed.
MP_FLUTTER_EXPORT void MpFlutterTtsInputDetach(MpFlutterTtsInput* input);

#endif
