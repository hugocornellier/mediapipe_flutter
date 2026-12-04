// Exercise the Text to Speech guard's cancels, and its handles across
// threads, under AddressSanitizer.
#include "text_to_speech_guard.h"

#include <assert.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// Stand-ins for Google's cancels: each writes to its handle, which
// AddressSanitizer reports if the handle has been freed.
static atomic_int cancels;
static atomic_int stream_cancels;

static void cancel(void* tts) {
  *(volatile int*)tts = 1;
  atomic_fetch_add(&cancels, 1);
}

static void stream_cancel(void* stream) {
  *(volatile int*)stream = 1;
  atomic_fetch_add(&stream_cancels, 1);
}

static void test_cancels(void) {
  MpFlutterTtsGuard* guard = MpFlutterTtsGuardNew(cancel, stream_cancel);
  assert(guard);
  int tts = 0;
  int stream = 0;

  // Nothing running: nothing to cancel, and the next request runs.
  MpFlutterTtsGuardCancel(guard, 0);
  assert(atomic_load(&cancels) == 0);
  assert(MpFlutterTtsGuardBegin(guard, 1, &tts));
  MpFlutterTtsGuardCancel(guard, 1);
  assert(atomic_load(&cancels) == 1 && tts == 1);
  assert(MpFlutterTtsGuardEnd(guard));

  // A cancel covers a request still waiting, and not a later one.
  MpFlutterTtsGuardCancel(guard, 3);
  assert(!MpFlutterTtsGuardBegin(guard, 2, &tts));
  assert(!MpFlutterTtsGuardBegin(guard, 3, &tts));
  assert(MpFlutterTtsGuardBegin(guard, 4, &tts));
  assert(!MpFlutterTtsGuardEnd(guard));

  // A stream takes the stream's cancel, repeated if it came while starting.
  assert(MpFlutterTtsGuardBegin(guard, 5, &tts));
  MpFlutterTtsGuardCancel(guard, 5);
  assert(atomic_load(&cancels) == 2);
  MpFlutterTtsGuardSetStream(guard, &stream);
  assert(atomic_load(&stream_cancels) == 1 && stream == 1);
  MpFlutterTtsGuardCancel(guard, 5);
  assert(atomic_load(&stream_cancels) == 2 && atomic_load(&cancels) == 2);
  MpFlutterTtsGuardSetStream(guard, NULL);
  assert(MpFlutterTtsGuardEnd(guard));

  // One stream's cancel reaches only that stream, and only while it runs.
  assert(MpFlutterTtsGuardBegin(guard, 6, &tts));
  MpFlutterTtsGuardSetStream(guard, &stream);
  MpFlutterTtsGuardCancelStream(guard, 5);
  assert(atomic_load(&stream_cancels) == 2);
  MpFlutterTtsGuardCancelStream(guard, 6);
  assert(atomic_load(&stream_cancels) == 3);
  assert(!MpFlutterTtsGuardEnd(guard));
  MpFlutterTtsGuardCancelStream(guard, 6);
  MpFlutterTtsGuardCancel(guard, 6);
  assert(atomic_load(&stream_cancels) == 3 && atomic_load(&cancels) == 2);
  MpFlutterTtsGuardFree(guard);
}

// The worker opens and frees handles for each request while another thread
// cancels: no cancel may reach a freed one.
enum { kRequests = 20000 };
static MpFlutterTtsGuard* shared;
static atomic_int done;

static void* worker(void* unused) {
  (void)unused;
  for (int64_t request = 1; request <= kRequests; ++request) {
    int* tts = malloc(sizeof(int));
    if (MpFlutterTtsGuardBegin(shared, request, tts)) {
      if (request % 2 == 0) {
        int* stream = malloc(sizeof(int));
        MpFlutterTtsGuardSetStream(shared, stream);
        MpFlutterTtsGuardSetStream(shared, NULL);
        free(stream);
      }
      MpFlutterTtsGuardEnd(shared);
    }
    free(tts);
  }
  atomic_store(&done, 1);
  return NULL;
}

static void* canceller(void* unused) {
  (void)unused;
  for (int64_t i = 1; !atomic_load(&done); ++i) {
    if (i % 3 == 0) {
      MpFlutterTtsGuardCancelStream(shared, i % kRequests);
    } else {
      MpFlutterTtsGuardCancel(shared, i % kRequests);
    }
  }
  return NULL;
}

static void test_threads(void) {
  shared = MpFlutterTtsGuardNew(cancel, stream_cancel);
  assert(shared);
  pthread_t threads[3];
  assert(pthread_create(&threads[0], NULL, worker, NULL) == 0);
  assert(pthread_create(&threads[1], NULL, canceller, NULL) == 0);
  assert(pthread_create(&threads[2], NULL, canceller, NULL) == 0);
  for (int i = 0; i < 3; ++i) assert(pthread_join(threads[i], NULL) == 0);
  MpFlutterTtsGuardFree(shared);
}

// Stand-ins for Google's push and finish: each appends to the stream it is
// given, a buffer AddressSanitizer reports if freed, and fails on "fail".
typedef struct {
  char text[1 << 16];
  size_t length;
  int finishes;
} FakeStream;

static int push(void* stream, const char* text, char** error) {
  (void)error;
  if (strcmp(text, "fail") == 0) return 3;
  FakeStream* fake = stream;
  const size_t added = strlen(text);
  assert(fake->length + added < sizeof(fake->text));
  memcpy(fake->text + fake->length, text, added + 1);
  fake->length += added;
  return 0;
}

static int finish(void* stream, char** error) {
  (void)error;
  ((FakeStream*)stream)->finishes++;
  return 0;
}

static void test_input(void) {
  char* error = NULL;
  FakeStream* stream = calloc(1, sizeof(FakeStream));
  assert(stream);

  // Text before the stream opens waits, in order, with the finish.
  MpFlutterTtsInput* input = MpFlutterTtsInputNew(push, finish);
  assert(input);
  assert(MpFlutterTtsInputPush(input, "Hello ", &error) == 0);
  assert(MpFlutterTtsInputPush(input, "there.", &error) == 0);
  assert(MpFlutterTtsInputFinish(input, &error) == 0);
  assert(stream->length == 0 && stream->finishes == 0);
  assert(MpFlutterTtsInputAttach(input, stream, &error) == 0);
  assert(strcmp(stream->text, "Hello there.") == 0 && stream->finishes == 1);
  MpFlutterTtsInputDetach(input);
  assert(MpFlutterTtsInputPush(input, "late", &error) == kMpFlutterTtsInputClosed);
  assert(MpFlutterTtsInputFinish(input, &error) == kMpFlutterTtsInputClosed);
  assert(strcmp(stream->text, "Hello there.") == 0 && stream->finishes == 1);
  MpFlutterTtsInputFree(input);

  // Once open, text goes straight to Google, failures included.
  memset(stream, 0, sizeof(*stream));
  input = MpFlutterTtsInputNew(push, finish);
  assert(MpFlutterTtsInputAttach(input, stream, &error) == 0);
  assert(stream->length == 0 && stream->finishes == 0);
  assert(MpFlutterTtsInputPush(input, "One. ", &error) == 0);
  assert(MpFlutterTtsInputPush(input, "fail", &error) == 3);
  assert(MpFlutterTtsInputPush(input, "Two.", &error) == 0);
  assert(MpFlutterTtsInputFinish(input, &error) == 0);
  assert(strcmp(stream->text, "One. Two.") == 0 && stream->finishes == 1);
  MpFlutterTtsInputDetach(input);
  MpFlutterTtsInputFree(input);

  // A failure handing over the waiting text leaves the stream unpublished.
  memset(stream, 0, sizeof(*stream));
  input = MpFlutterTtsInputNew(push, finish);
  assert(MpFlutterTtsInputPush(input, "fail", &error) == 0);
  assert(MpFlutterTtsInputFinish(input, &error) == 0);
  assert(MpFlutterTtsInputAttach(input, stream, &error) == 3);
  assert(stream->finishes == 0);
  MpFlutterTtsInputDetach(input);
  assert(MpFlutterTtsInputPush(input, "late", &error) == kMpFlutterTtsInputClosed);
  MpFlutterTtsInputFree(input);

  // Freed unused, with text waiting.
  input = MpFlutterTtsInputNew(push, finish);
  assert(MpFlutterTtsInputPush(input, "never read", &error) == 0);
  MpFlutterTtsInputFree(input);
  free(stream);
}

// The caller pushes numbered pieces while the worker attaches the stream and
// later withdraws and frees it: every piece arrives once, in order, before
// the withdrawal, and none reaches the freed stream.
enum { kInputRounds = 2000 };
static MpFlutterTtsInput* shared_input;
static atomic_int input_ready;
static atomic_int accepted;

static void* pusher(void* unused) {
  (void)unused;
  char* error = NULL;
  while (!atomic_load(&input_ready)) {
  }
  for (int i = 0; i < 50; ++i) {
    if (MpFlutterTtsInputPush(shared_input, "x", &error) != 0) break;
    atomic_fetch_add(&accepted, 1);
  }
  return NULL;
}

static void test_input_threads(void) {
  for (int round = 0; round < kInputRounds; ++round) {
    FakeStream* stream = calloc(1, sizeof(FakeStream));
    assert(stream);
    shared_input = MpFlutterTtsInputNew(push, finish);
    assert(shared_input);
    atomic_store(&input_ready, 0);
    atomic_store(&accepted, 0);
    pthread_t thread;
    assert(pthread_create(&thread, NULL, pusher, NULL) == 0);
    char* error = NULL;
    atomic_store(&input_ready, 1);
    if (round % 2) assert(MpFlutterTtsInputAttach(shared_input, stream, &error) == 0);
    MpFlutterTtsInputDetach(shared_input);
    const size_t delivered = stream->length;
    free(stream);
    assert(pthread_join(thread, NULL) == 0);
    // Text pushed before the attach went over in it; on even rounds the
    // stream never opened, so it went nowhere.
    if (round % 2) assert(delivered == (size_t)atomic_load(&accepted));
    MpFlutterTtsInputFree(shared_input);
  }
}

int main(void) {
  test_cancels();
  test_threads();
  test_input();
  test_input_threads();
  return 0;
}
