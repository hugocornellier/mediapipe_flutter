// Copyright 2026. Licensed under Apache-2.0 (see the repository LICENSE).
#include "text_to_speech_guard.h"

#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static SRWLOCK lock = SRWLOCK_INIT;
static void Lock(void) { AcquireSRWLockExclusive(&lock); }
static void Unlock(void) { ReleaseSRWLockExclusive(&lock); }
#else
#include <pthread.h>
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static void Lock(void) { pthread_mutex_lock(&lock); }
static void Unlock(void) { pthread_mutex_unlock(&lock); }
#endif

// Why this is race free: one lock guards every field, and the caller calls
// Google's cancels only while holding it, on handles it reads under it. The
// worker publishes a handle under the lock before a request uses it, and
// withdraws it under the lock before Google frees it, so a cancel either
// finishes before the withdrawal or sees no handle. Google's cancels are
// lock free, so holding the lock across them blocks nothing for long.
//
// Google resets a task's cancel when a synthesis begins, so a cancel landing
// between Begin and that reset is lost to Google; End still reports it, and
// the worker discards the result. A stream's cancel stays set, so SetStream
// repeats one that came while the stream was starting.
struct MpFlutterTtsGuard {
  MpFlutterTtsCancel cancel;
  MpFlutterTtsCancel stream_cancel;
  int64_t running;          // The request the worker runs; 0 between requests.
  int64_t cancelled_through;
  void* tts;                // Published while a request runs.
  void* stream;             // Published while the running request's stream is open.
};

static bool Covered(const MpFlutterTtsGuard* guard) {
  return guard->running != 0 && guard->running <= guard->cancelled_through;
}

MpFlutterTtsGuard* MpFlutterTtsGuardNew(MpFlutterTtsCancel cancel,
                                        MpFlutterTtsCancel stream_cancel) {
  MpFlutterTtsGuard* guard = calloc(1, sizeof(*guard));
  if (!guard) return NULL;
  guard->cancel = cancel;
  guard->stream_cancel = stream_cancel;
  return guard;
}

void MpFlutterTtsGuardFree(MpFlutterTtsGuard* guard) { free(guard); }

bool MpFlutterTtsGuardBegin(MpFlutterTtsGuard* guard, int64_t request, void* tts) {
  Lock();
  const bool start = request > guard->cancelled_through;
  if (start) {
    guard->running = request;
    guard->tts = tts;
  }
  Unlock();
  return start;
}

void MpFlutterTtsGuardSetStream(MpFlutterTtsGuard* guard, void* stream) {
  Lock();
  guard->stream = stream;
  if (stream && Covered(guard)) guard->stream_cancel(stream);
  Unlock();
}

bool MpFlutterTtsGuardEnd(MpFlutterTtsGuard* guard) {
  Lock();
  const bool cancelled = Covered(guard);
  guard->running = 0;
  guard->tts = NULL;
  guard->stream = NULL;
  Unlock();
  return cancelled;
}

void MpFlutterTtsGuardCancel(MpFlutterTtsGuard* guard, int64_t through) {
  Lock();
  if (through > guard->cancelled_through) guard->cancelled_through = through;
  if (Covered(guard)) {
    if (guard->stream) {
      guard->stream_cancel(guard->stream);
    } else if (guard->tts) {
      guard->cancel(guard->tts);
    }
  }
  Unlock();
}

void MpFlutterTtsGuardCancelStream(MpFlutterTtsGuard* guard, int64_t request) {
  Lock();
  if (guard->running == request && guard->stream) guard->stream_cancel(guard->stream);
  Unlock();
}

// The input's lock is its own, so a push that waits inside Google's library
// holds up neither the guards nor other streams; the worker's reads take no
// lock, so they drain what a waiting push needs drained.
struct MpFlutterTtsInput {
#if defined(_WIN32)
  SRWLOCK lock;
#else
  pthread_mutex_t lock;
#endif
  MpFlutterTtsPushText push;
  MpFlutterTtsFinishInput finish;
  void* stream;    // Published while the worker's stream is open.
  bool closed;     // Withdrawn: the stream is closing or closed.
  bool finished;   // The caller ended the input before the stream opened.
  char* pending;   // Text the caller pushed before the stream opened,
  size_t length;   // without its terminator.
};

static void InputLock(MpFlutterTtsInput* input) {
#if defined(_WIN32)
  AcquireSRWLockExclusive(&input->lock);
#else
  pthread_mutex_lock(&input->lock);
#endif
}

static void InputUnlock(MpFlutterTtsInput* input) {
#if defined(_WIN32)
  ReleaseSRWLockExclusive(&input->lock);
#else
  pthread_mutex_unlock(&input->lock);
#endif
}

MpFlutterTtsInput* MpFlutterTtsInputNew(MpFlutterTtsPushText push,
                                        MpFlutterTtsFinishInput finish) {
  MpFlutterTtsInput* input = calloc(1, sizeof(*input));
  if (!input) return NULL;
#if defined(_WIN32)
  InitializeSRWLock(&input->lock);
#else
  if (pthread_mutex_init(&input->lock, NULL) != 0) {
    free(input);
    return NULL;
  }
#endif
  input->push = push;
  input->finish = finish;
  return input;
}

void MpFlutterTtsInputFree(MpFlutterTtsInput* input) {
  if (!input) return;
#if !defined(_WIN32)
  pthread_mutex_destroy(&input->lock);
#endif
  free(input->pending);
  free(input);
}

int MpFlutterTtsInputPush(MpFlutterTtsInput* input, const char* text, char** error) {
  int status = 0;
  InputLock(input);
  if (input->closed) {
    status = kMpFlutterTtsInputClosed;
  } else if (input->stream) {
    status = input->push(input->stream, text, error);
  } else {
    const size_t added = strlen(text);
    char* grown = realloc(input->pending, input->length + added + 1);
    if (!grown) {
      status = kMpFlutterTtsInputNoMemory;
    } else {
      memcpy(grown + input->length, text, added + 1);
      input->pending = grown;
      input->length += added;
    }
  }
  InputUnlock(input);
  return status;
}

int MpFlutterTtsInputFinish(MpFlutterTtsInput* input, char** error) {
  int status = 0;
  InputLock(input);
  if (input->closed) {
    status = kMpFlutterTtsInputClosed;
  } else if (input->stream) {
    status = input->finish(input->stream, error);
  } else {
    input->finished = true;
  }
  InputUnlock(input);
  return status;
}

int MpFlutterTtsInputAttach(MpFlutterTtsInput* input, void* stream, char** error) {
  int status = 0;
  InputLock(input);
  if (input->pending) {
    status = input->push(stream, input->pending, error);
    free(input->pending);
    input->pending = NULL;
    input->length = 0;
  }
  if (status == 0 && input->finished) status = input->finish(stream, error);
  if (status == 0) input->stream = stream;
  InputUnlock(input);
  return status;
}

void MpFlutterTtsInputDetach(MpFlutterTtsInput* input) {
  InputLock(input);
  input->stream = NULL;
  input->closed = true;
  InputUnlock(input);
}
