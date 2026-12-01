// Probe: run one MediaPipe 1.3.0 vision task through the C API with a chosen
// delegate, GPU backend and LiteRT handle fields, and print one result line.
//
// usage: gpu130 <hand|gesture|pose|face> <model> <rgb file> <width> <height>
//               <cpu|gpu> [iterations]
// env:   GPU130_BACKEND=0..3          MpBaseOptions.gpu_backend
//        GPU130_HANDLE_LIB=<path.so>  dlopen it and put its LiteRtAcceleratorImpl
//                                     symbol in litert_gpu_accelerator_handle
//        GPU130_RUNTIME_HANDLE=1      also put the dlopen handle in
//                                     litert_runtime_handle
//        GPU130_PRELOAD=<path.so>     dlopen(RTLD_GLOBAL) before the task
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "vision/face_detector/face_detector.h"
#include "vision/gesture_recognizer/gesture_recognizer.h"
#include "vision/hand_landmarker/hand_landmarker.h"
#include "vision/pose_landmarker/pose_landmarker.h"

static double now_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

static void fail(const char* what, int status, char* err) {
  printf("RESULT status=FAIL step=%s code=%d error=\"%s\"\n", what, status,
         err ? err : "(none)");
  fflush(stdout);
  free(err);
  exit(2);
}

static unsigned char* read_file(const char* path, long* size) {
  FILE* f = fopen(path, "rb");
  if (!f) { perror(path); exit(1); }
  fseek(f, 0, SEEK_END);
  *size = ftell(f);
  fseek(f, 0, SEEK_SET);
  unsigned char* buf = malloc(*size);
  if (fread(buf, 1, *size, f) != (size_t)*size) { perror("read"); exit(1); }
  fclose(f);
  return buf;
}

int main(int argc, char** argv) {
  if (argc < 7) {
    fprintf(stderr, "usage: %s task model rgb w h cpu|gpu [iters]\n", argv[0]);
    return 1;
  }
  const char* task = argv[1];
  int w = atoi(argv[4]), h = atoi(argv[5]);
  int gpu = strcmp(argv[6], "gpu") == 0;
  int iters = argc > 7 ? atoi(argv[7]) : 5;

  struct MpBaseOptions base;
  memset(&base, 0, sizeof base);
  base.model_asset_path = argv[2];
  base.file_descriptor = -1;
  base.delegate = gpu ? MP_DELEGATE_GPU : MP_DELEGATE_CPU;
  base.host_environment = MP_HOST_ENVIRONMENT_FLUTTER;
#ifdef __ANDROID__
  base.host_system = MP_HOST_SYSTEM_ANDROID;
#else
  base.host_system = MP_HOST_SYSTEM_LINUX;
#endif
  base.host_version = "gpu130-probe";
  const char* backend = getenv("GPU130_BACKEND");
  if (backend) base.gpu_backend = (enum MpGpuBackend)atoi(backend);

  const char* preload = getenv("GPU130_PRELOAD");
  if (preload && *preload) {
    void* p = dlopen(preload, RTLD_NOW | RTLD_GLOBAL);
    fprintf(stderr, "gpu130: preload %s -> %p %s\n", preload, p,
            p ? "" : dlerror());
  }
  const char* handle_lib = getenv("GPU130_HANDLE_LIB");
  if (handle_lib && *handle_lib) {
    void* lib = dlopen(handle_lib, RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "gpu130: dlopen %s: %s\n", handle_lib, dlerror()); return 1; }
    void* def = dlsym(lib, "LiteRtAcceleratorImpl");
    fprintf(stderr, "gpu130: handle lib %s dlopen=%p LiteRtAcceleratorImpl=%p\n",
            handle_lib, lib, def);
    base.litert_gpu_accelerator_handle = (uintptr_t)def;
    if (getenv("GPU130_RUNTIME_HANDLE")) base.litert_runtime_handle = (uintptr_t)lib;
  }

  long rgb_size;
  unsigned char* rgb = read_file(argv[3], &rgb_size);
  if (rgb_size != (long)w * h * 3) { fprintf(stderr, "bad rgb size\n"); return 1; }
  char* err = NULL;
  MpImagePtr image = NULL;
  int s = MpImageCreateFromUint8Data(kMpImageFormatSrgb, w, h, rgb, (int)rgb_size,
                                     &image, &err);
  if (s) fail("image", s, err);

  double t0 = now_ms(), create_ms, first_ms = 0, sum_ms = 0;
  char summary[512] = "";
  if (strcmp(task, "hand") == 0 || strcmp(task, "gesture") == 0) {
    int gesture = task[0] == 'g';
    MpHandLandmarkerPtr hl = NULL;
    MpGestureRecognizerPtr gr = NULL;
    if (gesture) {
      struct MpGestureRecognizerOptions o;
      memset(&o, 0, sizeof o);
      o.base_options = base;
      o.running_mode = MP_RUNNING_MODE_IMAGE;
      o.num_hands = 2;
      o.min_hand_detection_confidence = o.min_hand_presence_confidence =
          o.min_tracking_confidence = 0.5f;
      o.canned_gestures_classifier_options.max_results = -1;
      o.custom_gestures_classifier_options.max_results = -1;
      s = MpGestureRecognizerCreate(&o, &gr, &err);
    } else {
      struct MpHandLandmarkerOptions o;
      memset(&o, 0, sizeof o);
      o.base_options = base;
      o.running_mode = MP_RUNNING_MODE_IMAGE;
      o.num_hands = 2;
      o.min_hand_detection_confidence = o.min_hand_presence_confidence =
          o.min_tracking_confidence = 0.5f;
      s = MpHandLandmarkerCreate(&o, &hl, &err);
    }
    create_ms = now_ms() - t0;
    if (s) fail("create", s, err);
    for (int i = 0; i < iters; ++i) {
      double t = now_ms();
      if (gesture) {
        MpGestureRecognizerResult r;
        s = MpGestureRecognizerRecognizeImage(gr, image, NULL, &r, &err);
        if (s) fail("detect", s, err);
        if (i == iters - 1) {
          const char* name = "-";
          float score = 0;
          if (r.gestures_count && r.gestures[0].categories_count) {
            name = r.gestures[0].categories[0].category_name;
            score = r.gestures[0].categories[0].score;
          }
          if (r.hand_landmarks_count)
            snprintf(summary, sizeof summary,
                     "hands=%u gesture=%s score=%.4f lm0=%.5f,%.5f,%.6f",
                     r.hand_landmarks_count, name, score,
                     r.hand_landmarks[0].landmarks[0].x,
                     r.hand_landmarks[0].landmarks[0].y,
                     r.hand_landmarks[0].landmarks[0].z);
          else
            snprintf(summary, sizeof summary, "hands=0");
        }
        MpGestureRecognizerCloseResult(&r);
      } else {
        MpHandLandmarkerResult r;
        s = MpHandLandmarkerDetectImage(hl, image, NULL, &r, &err);
        if (s) fail("detect", s, err);
        if (i == iters - 1) {
          if (r.hand_landmarks_count)
            snprintf(summary, sizeof summary,
                     "hands=%u lm0=%.5f,%.5f,%.6f lm8=%.5f,%.5f",
                     r.hand_landmarks_count,
                     r.hand_landmarks[0].landmarks[0].x,
                     r.hand_landmarks[0].landmarks[0].y,
                     r.hand_landmarks[0].landmarks[0].z,
                     r.hand_landmarks[0].landmarks[8].x,
                     r.hand_landmarks[0].landmarks[8].y);
          else
            snprintf(summary, sizeof summary, "hands=0");
        }
        MpHandLandmarkerCloseResult(&r);
      }
      double dt = now_ms() - t;
      if (i == 0) first_ms = dt; else sum_ms += dt;
    }
    if (gesture) MpGestureRecognizerClose(gr, NULL);
    else MpHandLandmarkerClose(hl, NULL);
  } else if (strcmp(task, "pose") == 0) {
    struct MpPoseLandmarkerOptions o;
    memset(&o, 0, sizeof o);
    o.base_options = base;
    o.running_mode = MP_RUNNING_MODE_IMAGE;
    o.num_poses = 1;
    o.min_pose_detection_confidence = o.min_pose_presence_confidence =
        o.min_tracking_confidence = 0.5f;
    MpPoseLandmarkerPtr pl = NULL;
    s = MpPoseLandmarkerCreate(&o, &pl, &err);
    create_ms = now_ms() - t0;
    if (s) fail("create", s, err);
    for (int i = 0; i < iters; ++i) {
      double t = now_ms();
      MpPoseLandmarkerResult r;
      s = MpPoseLandmarkerDetectImage(pl, image, NULL, &r, &err);
      if (s) fail("detect", s, err);
      if (i == iters - 1) {
        if (r.pose_landmarks_count)
          snprintf(summary, sizeof summary, "poses=%u lm0=%.5f,%.5f,%.5f lm15=%.5f,%.5f",
                   r.pose_landmarks_count, r.pose_landmarks[0].landmarks[0].x,
                   r.pose_landmarks[0].landmarks[0].y,
                   r.pose_landmarks[0].landmarks[0].z,
                   r.pose_landmarks[0].landmarks[15].x,
                   r.pose_landmarks[0].landmarks[15].y);
        else
          snprintf(summary, sizeof summary, "poses=0");
      }
      MpPoseLandmarkerCloseResult(&r);
      double dt = now_ms() - t;
      if (i == 0) first_ms = dt; else sum_ms += dt;
    }
    MpPoseLandmarkerClose(pl, NULL);
  } else {
    struct MpFaceDetectorOptions o;
    memset(&o, 0, sizeof o);
    o.base_options = base;
    o.running_mode = MP_RUNNING_MODE_IMAGE;
    o.min_detection_confidence = 0.5f;
    o.min_suppression_threshold = 0.3f;
    MpFaceDetectorPtr fd = NULL;
    s = MpFaceDetectorCreate(&o, &fd, &err);
    create_ms = now_ms() - t0;
    if (s) fail("create", s, err);
    for (int i = 0; i < iters; ++i) {
      double t = now_ms();
      MpFaceDetectorResult r;
      s = MpFaceDetectorDetectImage(fd, image, NULL, &r, &err);
      if (s) fail("detect", s, err);
      if (i == iters - 1) {
        if (r.detections_count) {
          struct MpDetection* d = &r.detections[0];
          snprintf(summary, sizeof summary,
                   "faces=%u box=%d,%d,%d,%d score=%.5f kp0=%.5f,%.5f",
                   r.detections_count, d->bounding_box.left, d->bounding_box.top,
                   d->bounding_box.right, d->bounding_box.bottom,
                   d->categories_count ? d->categories[0].score : 0.0f,
                   d->keypoints_count ? d->keypoints[0].x : 0.0f,
                   d->keypoints_count ? d->keypoints[0].y : 0.0f);
        } else {
          snprintf(summary, sizeof summary, "faces=0");
        }
      }
      MpFaceDetectorCloseResult(&r);
      double dt = now_ms() - t;
      if (i == 0) first_ms = dt; else sum_ms += dt;
    }
    MpFaceDetectorClose(fd, NULL);
  }
  printf("RESULT status=OK create_ms=%.1f first_ms=%.1f mean_ms=%.1f %s\n",
         create_ms, first_ms, iters > 1 ? sum_ms / (iters - 1) : 0.0, summary);
  MpImageFree(image);
  free(rgb);
  return 0;
}
