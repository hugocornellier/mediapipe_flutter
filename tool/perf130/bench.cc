// perf130: MediaPipe Tasks C API latency benchmark, 1.2.3 vs 1.3.0.
//
// One source, compiled twice: -Iinc123 (1.2.3 headers) or -Iinc130 -DMP130
// (1.3.0 headers). The family library is opened at run time (dlopen /
// LoadLibrary), so no import libraries are needed on Windows.
//
// Usage:
//   bench <task> <lib> <model> <input> <delegate:default|cpu|gpu>
//         <threads:int, -1 = leave unset> <xnnpack:-1|0|1> <iters>
//         [gpu_cache_dir|-] [label]
// Prints one CSV line on stdout:
//   ver,task,delegate,threads,xnn,cache,label,ok,load_ms,first_ms,
//   median_ms,p90_ms,min_ms,mean_ms,iters,check,error
#define MP_EXPORT
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static void* open_lib(const char* p) {
  return (void*)LoadLibraryExA(p, nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
}
static void* sym(void* h, const char* n) {
  return (void*)GetProcAddress((HMODULE)h, n);
}
static std::string lib_error() {
  return "LoadLibrary error " + std::to_string(GetLastError());
}
#else
#include <dlfcn.h>
static void* open_lib(const char* p) { return dlopen(p, RTLD_NOW | RTLD_LOCAL); }
static void* sym(void* h, const char* n) { return dlsym(h, n); }
static std::string lib_error() {
  const char* e = dlerror();
  return e ? e : "dlopen failed";
}
#endif

#if defined(FAM_VISION)
#include "mediapipe_tasks_vision.h"
#elif defined(FAM_TEXT)
#include "mediapipe_tasks_text.h"
#elif defined(FAM_AUDIO)
#include "mediapipe_tasks_audio.h"
#elif defined(FAM_DECISION)
#include "mediapipe_tasks_decision.h"
#endif

#ifdef MP130
static const char* kVer = "1.3.0";
#else
static const char* kVer = "1.2.3";
#endif

static void* g_lib = nullptr;
static std::string g_err;

#define LOAD(fn)                                                  \
  auto p_##fn = (decltype(&fn))sym(g_lib, #fn);                   \
  if (!p_##fn) {                                                  \
    fail(std::string("missing symbol ") + #fn);                   \
    return;                                                       \
  }

using clk = std::chrono::steady_clock;
static double ms_since(clk::time_point t) {
  return std::chrono::duration<double, std::milli>(clk::now() - t).count();
}

struct Cfg {
  std::string task, lib, model, input, delegate, cache, label;
  int threads = -1, xnn = -1, iters = 30;
};
static Cfg C;

struct Out {
  bool ok = false;
  double load = NAN, first = NAN;
  std::vector<double> lat;
  std::string check, error;
};
static Out O;

static void fail(const std::string& e) {
  O.ok = false;
  O.error = e;
}
static void fail_status(const char* what, int st, char* err) {
  fail(std::string(what) + " status " + std::to_string(st) +
       (err ? std::string(": ") + err : std::string()));
}

static void fill_base(MpBaseOptions& b) {
  b.model_asset_path = C.model.c_str();
  b.file_descriptor = -1;
  if (C.delegate == "cpu") b.delegate = MP_DELEGATE_CPU;
  else if (C.delegate == "gpu") b.delegate = MP_DELEGATE_GPU;
  else b.delegate = MP_DELEGATE_DEFAULT;
#ifdef MP130
  if (C.threads >= 0) b.cpu_num_threads = C.threads;
  if (C.xnn >= 0) b.cpu_use_xnnpack = C.xnn != 0;
  if (!C.cache.empty() && C.cache != "-") {
    static std::string kern, dir;
    dir = C.cache;
    kern = C.cache + "/kernels.bin";
    b.gpu_cached_kernel_path = kern.c_str();
    b.gpu_serialized_model_dir = dir.c_str();
    b.gpu_model_token = "perf130";
  }
#endif
}

#ifndef FAM_DECISION
static void fill_cls(MpClassifierOptions& c, int max_results) {
  c.display_names_locale = nullptr;
  c.max_results = max_results;
  c.score_threshold = 0.0f;
}
#endif

// Times create, the first call and `iters` steady calls. `run` returns 0 on
// success and fills O.check on its first call.
template <class Create, class Run, class Close>
static void measure(Create create, Run run, Close close) {
  auto t0 = clk::now();
  if (!create()) return;
  O.load = ms_since(t0);
  t0 = clk::now();
  if (!run(true)) { close(); return; }
  O.first = ms_since(t0);
  for (int i = 0; i < C.iters; ++i) {
    t0 = clk::now();
    if (!run(false)) { close(); return; }
    O.lat.push_back(ms_since(t0));
  }
  close();
  O.ok = true;
}

#if defined(FAM_VISION)
static MpImagePtr load_image() {
  auto f = (decltype(&MpImageCreateFromFile))sym(g_lib, "MpImageCreateFromFile");
  if (!f) { fail("missing MpImageCreateFromFile"); return nullptr; }
  MpImagePtr img = nullptr;
  char* err = nullptr;
  int st = f(C.input.c_str(), &img, &err);
  if (st != 0 || !img) { fail_status("MpImageCreateFromFile", st, err); return nullptr; }
  return img;
}

static char g_buf[256];
#define CHK(...) (snprintf(g_buf, sizeof g_buf, __VA_ARGS__), O.check = g_buf)

// Generic vision task: Opts/Ptr/Result types and the four functions.
#define VISION_TASK(NAME, OPTS, PTR, RES, CREATE, RUNFN, CLOSERES, CLOSE,    \
                    SETUP, CHECK)                                            \
  static void NAME() {                                                       \
    LOAD(CREATE) LOAD(RUNFN) LOAD(CLOSERES) LOAD(CLOSE)                      \
    MpImagePtr img = load_image();                                           \
    if (!img) return;                                                        \
    OPTS o{};                                                                \
    fill_base(o.base_options);                                               \
    o.running_mode = MP_RUNNING_MODE_IMAGE;                                  \
    SETUP;                                                                   \
    PTR t = nullptr;                                                         \
    char* err = nullptr;                                                     \
    measure(                                                                 \
        [&] {                                                                \
          int st = p_##CREATE(&o, &t, &err);                                 \
          if (st != 0 || !t) { fail_status(#CREATE, st, err); return false; } \
          return true;                                                       \
        },                                                                   \
        [&](bool first) {                                                    \
          RES r{};                                                           \
          int st = p_##RUNFN(t, img, nullptr, &r, &err);                     \
          if (st != 0) { fail_status(#RUNFN, st, err); return false; }       \
          if (first) { CHECK; }                                              \
          p_##CLOSERES(&r);                                                  \
          return true;                                                       \
        },                                                                   \
        [&] { p_##CLOSE(t, &err); });                                        \
  }

VISION_TASK(image_classifier, MpImageClassifierOptions, MpImageClassifierPtr,
            MpImageClassifierResult, MpImageClassifierCreate,
            MpImageClassifierClassifyImage, MpImageClassifierCloseResult,
            MpImageClassifierClose, fill_cls(o.classifier_options, 3),
            (r.classifications_count && r.classifications[0].categories_count
                 ? CHK("top=%d:%.3f", r.classifications[0].categories[0].index,
                       r.classifications[0].categories[0].score)
                 : CHK("none")))

#ifdef MP130
#define IMG_EMB_OPTS MpImageEmbedderOptions
#else
#define IMG_EMB_OPTS ImageEmbedderOptions
#endif
VISION_TASK(image_embedder, IMG_EMB_OPTS, MpImageEmbedderPtr,
            ImageEmbedderResult, MpImageEmbedderCreate,
            MpImageEmbedderEmbedImage, MpImageEmbedderCloseResult,
            MpImageEmbedderClose, o.embedder_options.l2_normalize = true,
            (r.embeddings_count
                 ? CHK("dim=%u v0=%.4f", r.embeddings[0].values_count,
                       r.embeddings[0].float_embedding
                           ? r.embeddings[0].float_embedding[0]
                           : 0.f)
                 : CHK("none")))

VISION_TASK(object_detector, MpObjectDetectorOptions, MpObjectDetectorPtr,
            MpObjectDetectorResult, MpObjectDetectorCreate,
            MpObjectDetectorDetectImage, MpObjectDetectorCloseResult,
            MpObjectDetectorClose,
            (o.max_results = 5, o.score_threshold = 0.3f),
            CHK("n=%u", r.detections_count))

VISION_TASK(face_detector, MpFaceDetectorOptions, MpFaceDetectorPtr,
            MpFaceDetectorResult, MpFaceDetectorCreate,
            MpFaceDetectorDetectImage, MpFaceDetectorCloseResult,
            MpFaceDetectorClose,
            (o.min_detection_confidence = 0.5f,
             o.min_suppression_threshold = 0.3f),
            CHK("n=%u", r.detections_count))

VISION_TASK(face_landmarker, MpFaceLandmarkerOptions, MpFaceLandmarkerPtr,
            MpFaceLandmarkerResult, MpFaceLandmarkerCreate,
            MpFaceLandmarkerDetectImage, MpFaceLandmarkerCloseResult,
            MpFaceLandmarkerClose,
            (o.num_faces = 1, o.min_face_detection_confidence = 0.5f,
             o.min_face_presence_confidence = 0.5f,
             o.min_tracking_confidence = 0.5f,
             o.output_face_blendshapes = false,
             o.output_facial_transformation_matrixes = false),
            CHK("faces=%u", r.face_landmarks_count))

VISION_TASK(hand_landmarker, MpHandLandmarkerOptions, MpHandLandmarkerPtr,
            MpHandLandmarkerResult, MpHandLandmarkerCreate,
            MpHandLandmarkerDetectImage, MpHandLandmarkerCloseResult,
            MpHandLandmarkerClose,
            (o.num_hands = 2, o.min_hand_detection_confidence = 0.5f,
             o.min_hand_presence_confidence = 0.5f,
             o.min_tracking_confidence = 0.5f),
            CHK("hands=%u", r.hand_landmarks_count))

VISION_TASK(gesture_recognizer, MpGestureRecognizerOptions,
            MpGestureRecognizerPtr, MpGestureRecognizerResult,
            MpGestureRecognizerCreate, MpGestureRecognizerRecognizeImage,
            MpGestureRecognizerCloseResult, MpGestureRecognizerClose,
            (o.num_hands = 2, o.min_hand_detection_confidence = 0.5f,
             o.min_hand_presence_confidence = 0.5f,
             o.min_tracking_confidence = 0.5f,
             fill_cls(o.canned_gestures_classifier_options, -1),
             fill_cls(o.custom_gestures_classifier_options, -1)),
            CHK("hands=%u", r.hand_landmarks_count))

VISION_TASK(pose_landmarker, MpPoseLandmarkerOptions, MpPoseLandmarkerPtr,
            MpPoseLandmarkerResult, MpPoseLandmarkerCreate,
            MpPoseLandmarkerDetectImage, MpPoseLandmarkerCloseResult,
            MpPoseLandmarkerClose,
            (o.num_poses = 1, o.min_pose_detection_confidence = 0.5f,
             o.min_pose_presence_confidence = 0.5f,
             o.min_tracking_confidence = 0.5f,
             o.output_segmentation_masks = false),
            CHK("poses=%u", r.pose_landmarks_count))

VISION_TASK(holistic_landmarker, MpHolisticLandmarkerOptions,
            MpHolisticLandmarkerPtr, MpHolisticLandmarkerResult,
            MpHolisticLandmarkerCreate, MpHolisticLandmarkerDetectImage,
            MpHolisticLandmarkerCloseResult, MpHolisticLandmarkerClose,
            (o.min_face_detection_confidence = 0.5f,
             o.min_face_suppression_threshold = 0.3f,
             o.min_face_presence_confidence = 0.5f,
             o.min_hand_landmarks_confidence = 0.5f,
             o.min_pose_detection_confidence = 0.5f,
             o.min_pose_suppression_threshold = 0.3f,
             o.min_pose_presence_confidence = 0.5f,
             o.output_face_blendshapes = false,
             o.output_pose_segmentation_masks = false),
            CHK("ok"))

VISION_TASK(image_segmenter, MpImageSegmenterOptions, MpImageSegmenterPtr,
            MpImageSegmenterResult, MpImageSegmenterCreate,
            MpImageSegmenterSegmentImage, MpImageSegmenterCloseResult,
            MpImageSegmenterClose,
            (o.display_names_locale = "en",
             o.output_confidence_masks = true, o.output_category_mask = true),
            CHK("masks=%u", r.confidence_masks_count))

static void interactive_segmenter() {
  LOAD(MpInteractiveSegmenterCreate) LOAD(MpInteractiveSegmenterSetImage)
  LOAD(MpInteractiveSegmenterSegment) LOAD(MpInteractiveSegmenterClose)
  LOAD(MpImageFree)
  MpImagePtr img = load_image();
  if (!img) return;
  MpInteractiveSegmenterOptions o{};
  fill_base(o.base_options);
  MpInteractiveSegmenterPtr t = nullptr;
  char* err = nullptr;
  MpStrokePoint pts[1] = {{0.44f, 0.70f}};
  MpStroke stroke{};
  stroke.brush_mode = MP_BRUSH_MODE_POSITIVE;
  stroke.points = pts;
  stroke.points_count = 1;
  stroke.is_completed = true;
  MpStrokes strokes{&stroke, 1};
  // One call = SetImage + Segment: what an app does per new photo.
  measure(
      [&] {
        int st = p_MpInteractiveSegmenterCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        int st = p_MpInteractiveSegmenterSetImage(t, img, &err);
        if (st != 0) { fail_status("SetImage", st, err); return false; }
        MpImagePtr mask = nullptr;
        st = p_MpInteractiveSegmenterSegment(t, &strokes, &mask, &err);
        if (st != 0) { fail_status("Segment", st, err); return false; }
        if (first) O.check = "mask";
        if (mask) p_MpImageFree(mask);
        return true;
      },
      [&] { p_MpInteractiveSegmenterClose(t, &err); });
}

static void interactive_segmenter_legacy() {
  LOAD(MpInteractiveSegmenterLegacyCreate)
  LOAD(MpInteractiveSegmenterLegacySegmentImage)
  LOAD(MpInteractiveSegmenterLegacyCloseResult)
  LOAD(MpInteractiveSegmenterLegacyClose)
  MpImagePtr img = load_image();
  if (!img) return;
  MpInteractiveSegmenterLegacyOptions o{};
  fill_base(o.base_options);
  o.display_names_locale = nullptr;
  o.output_confidence_masks = true;
  o.output_category_mask = true;
  MpInteractiveSegmenterLegacyPtr t = nullptr;
  char* err = nullptr;
  MpRegionOfInterest roi{};
  roi.format = MP_REGION_OF_INTEREST_FORMAT_KEYPOINT;
  roi.keypoint.x = 0.44f;
  roi.keypoint.y = 0.70f;
  measure(
      [&] {
        int st = p_MpInteractiveSegmenterLegacyCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpImageSegmenterResult r{};
        int st = p_MpInteractiveSegmenterLegacySegmentImage(t, img, &roi,
                                                            nullptr, &r, &err);
        if (st != 0) { fail_status("Segment", st, err); return false; }
        if (first) CHK("masks=%u", r.confidence_masks_count);
        p_MpInteractiveSegmenterLegacyCloseResult(&r);
        return true;
      },
      [&] { p_MpInteractiveSegmenterLegacyClose(t, &err); });
}
#endif  // FAM_VISION

#if defined(FAM_TEXT)
static char g_buf[256];
#define CHK(...) (snprintf(g_buf, sizeof g_buf, __VA_ARGS__), O.check = g_buf)
static const char* kText =
    "It's beautiful outside today, and I am really enjoying this walk in the "
    "park with my friends.";

static void text_classifier() {
  LOAD(MpTextClassifierCreate) LOAD(MpTextClassifierClassify)
  LOAD(MpTextClassifierCloseResult) LOAD(MpTextClassifierClose)
  MpTextClassifierOptions o{};
  fill_base(o.base_options);
  fill_cls(o.classifier_options, -1);
  MpTextClassifierPtr t = nullptr;
  char* err = nullptr;
  measure(
      [&] {
        int st = p_MpTextClassifierCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpTextClassifierResult r{};
        int st = p_MpTextClassifierClassify(t, kText, &r, &err);
        if (st != 0) { fail_status("Classify", st, err); return false; }
        if (first && r.classifications_count &&
            r.classifications[0].categories_count)
          CHK("top=%d:%.3f", r.classifications[0].categories[0].index,
              r.classifications[0].categories[0].score);
        p_MpTextClassifierCloseResult(&r);
        return true;
      },
      [&] { p_MpTextClassifierClose(t, &err); });
}

static void text_embedder() {
  LOAD(MpTextEmbedderCreate) LOAD(MpTextEmbedderEmbed)
  LOAD(MpTextEmbedderCloseResult) LOAD(MpTextEmbedderClose)
  MpTextEmbedderOptions o{};
  fill_base(o.base_options);
  o.embedder_options.l2_normalize = true;
  MpTextEmbedderPtr t = nullptr;
  char* err = nullptr;
  measure(
      [&] {
        int st = p_MpTextEmbedderCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpTextEmbedderResult r{};
        int st = p_MpTextEmbedderEmbed(t, kText, nullptr, &r, &err);
        if (st != 0) { fail_status("Embed", st, err); return false; }
        if (first && r.embeddings_count)
          CHK("dim=%u v0=%.4f", r.embeddings[0].values_count,
              r.embeddings[0].float_embedding ? r.embeddings[0].float_embedding[0]
                                              : 0.f);
        p_MpTextEmbedderCloseResult(&r);
        return true;
      },
      [&] { p_MpTextEmbedderClose(t, &err); });
}

static void language_detector() {
  LOAD(MpLanguageDetectorCreate) LOAD(MpLanguageDetectorDetect)
  LOAD(MpLanguageDetectorCloseResult) LOAD(MpLanguageDetectorClose)
  MpLanguageDetectorOptions o{};
  fill_base(o.base_options);
  fill_cls(o.classifier_options, -1);
  MpLanguageDetectorPtr t = nullptr;
  char* err = nullptr;
  measure(
      [&] {
        int st = p_MpLanguageDetectorCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpLanguageDetectorResult r{};
        int st = p_MpLanguageDetectorDetect(t, kText, &r, &err);
        if (st != 0) { fail_status("Detect", st, err); return false; }
        if (first) CHK("n=%u", r.predictions_count);
        p_MpLanguageDetectorCloseResult(&r);
        return true;
      },
      [&] { p_MpLanguageDetectorClose(t, &err); });
}
#endif  // FAM_TEXT

#if defined(FAM_AUDIO)
static char g_buf[256];
#define CHK(...) (snprintf(g_buf, sizeof g_buf, __VA_ARGS__), O.check = g_buf)
// Minimal 16-bit PCM mono WAV reader.
static bool read_wav(const std::string& path, std::vector<float>& out,
                     double& rate) {
  FILE* f = fopen(path.c_str(), "rb");
  if (!f) return false;
  std::vector<unsigned char> b;
  unsigned char tmp[65536];
  size_t n;
  while ((n = fread(tmp, 1, sizeof tmp, f)) > 0) b.insert(b.end(), tmp, tmp + n);
  fclose(f);
  if (b.size() < 44 || memcmp(b.data(), "RIFF", 4) || memcmp(b.data() + 8, "WAVE", 4))
    return false;
  size_t p = 12;
  int bits = 16;
  while (p + 8 <= b.size()) {
    uint32_t sz = b[p + 4] | b[p + 5] << 8 | b[p + 6] << 16 | (uint32_t)b[p + 7] << 24;
    if (!memcmp(b.data() + p, "fmt ", 4)) {
      rate = b[p + 12] | b[p + 13] << 8 | b[p + 14] << 16 | (uint32_t)b[p + 15] << 24;
      bits = b[p + 22] | b[p + 23] << 8;
    } else if (!memcmp(b.data() + p, "data", 4)) {
      if (bits != 16) return false;
      size_t end = std::min(b.size(), p + 8 + sz);
      for (size_t q = p + 8; q + 1 < end; q += 2)
        out.push_back((int16_t)(b[q] | b[q + 1] << 8) / 32768.0f);
      return true;
    }
    p += 8 + sz + (sz & 1);
  }
  return false;
}

static void audio_classifier() {
  LOAD(MpAudioClassifierCreate) LOAD(MpAudioClassifierClassify)
  LOAD(MpAudioClassifierCloseResult) LOAD(MpAudioClassifierClose)
  std::vector<float> samples;
  double rate = 0;
  if (!read_wav(C.input, samples, rate)) { fail("bad wav"); return; }
  MpAudioData data{};
  data.num_channels = 1;
  data.sample_rate = rate;
  data.audio_data = samples.data();
  data.audio_data_size = samples.size();
  MpAudioClassifierOptions o{};
  fill_base(o.base_options);
  fill_cls(o.classifier_options, 3);
  o.running_mode = kMpAudioRunningModeAudioClips;
  MpAudioClassifierPtr t = nullptr;
  char* err = nullptr;
  measure(
      [&] {
        int st = p_MpAudioClassifierCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpAudioClassifierResult r{};
        int st = p_MpAudioClassifierClassify(t, &data, &r, &err);
        if (st != 0) { fail_status("Classify", st, err); return false; }
        if (first) CHK("windows=%d", r.results_count);
        p_MpAudioClassifierCloseResult(&r);
        return true;
      },
      [&] { p_MpAudioClassifierClose(t, &err); });
}
#endif  // FAM_AUDIO

#if defined(FAM_DECISION)
static char g_buf[256];
#define CHK(...) (snprintf(g_buf, sizeof g_buf, __VA_ARGS__), O.check = g_buf)
static void decision_maker() {
  LOAD(MpDecisionMakerCreate) LOAD(MpDecisionMakerEvaluateBoolean)
  LOAD(MpDecisionMakerClose)
  MpDecisionMakerOptions o{};
  fill_base(o.base_options);
  o.max_num_tokens = 0;
  MpBooleanQuestion q{};
  q.condition = "The message is about the weather.";
  q.threshold = 0.5f;
  q.temperature = 1.0f;
  q.normalize_prior = false;
  MpDecisionMakerPtr t = nullptr;
  char* err = nullptr;
  measure(
      [&] {
        int st = p_MpDecisionMakerCreate(&o, &t, &err);
        if (st != 0 || !t) { fail_status("Create", st, err); return false; }
        return true;
      },
      [&](bool first) {
        MpBooleanResult r{};
        int st = p_MpDecisionMakerEvaluateBoolean(
            t, "It is going to rain all afternoon, bring an umbrella.", &q, &r,
            &err);
        if (st != 0) { fail_status("Evaluate", st, err); return false; }
        if (first) CHK("p=%.4f", r.probability_true);
        return true;
      },
      [&] { p_MpDecisionMakerClose(t, &err); });
}
#endif  // FAM_DECISION

int main(int argc, char** argv) {
  if (argc < 9) {
    fprintf(stderr,
            "usage: %s task lib model input delegate threads xnn iters "
            "[cache|-] [label]\n",
            argv[0]);
    return 2;
  }
  C.task = argv[1];
  C.lib = argv[2];
  C.model = argv[3];
  C.input = argv[4];
  C.delegate = argv[5];
  C.threads = atoi(argv[6]);
  C.xnn = atoi(argv[7]);
  C.iters = atoi(argv[8]);
  C.cache = argc > 9 ? argv[9] : "-";
  C.label = argc > 10 ? argv[10] : "";
  auto t0 = clk::now();
  g_lib = open_lib(C.lib.c_str());
  double dl = ms_since(t0);
  if (!g_lib) {
    fail("open: " + lib_error());
  } else {
    bool known = true;
#define T(name) else if (C.task == #name) name();
    if (false) {}
#if defined(FAM_VISION)
    T(image_classifier) T(image_embedder) T(object_detector) T(face_detector)
    T(face_landmarker) T(hand_landmarker) T(gesture_recognizer)
    T(pose_landmarker) T(holistic_landmarker) T(image_segmenter)
    T(interactive_segmenter) T(interactive_segmenter_legacy)
#elif defined(FAM_TEXT)
    T(text_classifier) T(text_embedder) T(language_detector)
#elif defined(FAM_AUDIO)
    T(audio_classifier)
#elif defined(FAM_DECISION)
    T(decision_maker)
#endif
    else known = false;
    if (!known) fail("unknown task " + C.task);
  }
  std::vector<double> s = O.lat;
  std::sort(s.begin(), s.end());
  double med = NAN, p90 = NAN, mn = NAN, mean = NAN;
  if (!s.empty()) {
    med = s.size() % 2 ? s[s.size() / 2]
                       : (s[s.size() / 2 - 1] + s[s.size() / 2]) / 2;
    p90 = s[std::min(s.size() - 1, (size_t)std::ceil(0.9 * s.size()) - 1)];
    mn = s.front();
    double sum = 0;
    for (double v : s) sum += v;
    mean = sum / s.size();
  }
  for (char& c : O.error) if (c == ',' || c == '\n' || c == '\r') c = ';';
  for (char& c : O.check) if (c == ',') c = ';';
  printf("%s,%s,%s,%d,%d,%s,%s,%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%zu,%.1f,%s,%s\n",
         kVer, C.task.c_str(), C.delegate.c_str(), C.threads, C.xnn,
         C.cache == "-" ? "none" : "dir", C.label.c_str(), O.ok ? 1 : 0, O.load,
         O.first, med, p90, mn, mean, s.size(), dl, O.check.c_str(),
         O.error.c_str());
  fflush(stdout);
  // Skip library teardown: some task libraries crash in static destructors.
  _Exit(O.ok ? 0 : 1);
}
