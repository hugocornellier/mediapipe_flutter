/*
 * iseg_repro.c: minimal MediaPipe Tasks C API Interactive Segmenter repro.
 *
 * Runs the stateful Interactive Segmenter (MpInteractiveSegmenter*) on CPU on
 * four fixed cases, writes each confidence mask as raw little-endian float32,
 * and compares it with a reference mask produced by Google's mediapipe 1.2.3
 * Python wheel (CPU, macOS arm64).
 *
 * Usage:
 *   iseg_repro MODEL.task INPUT_DIR REF_DIR OUT_DIR
 *     INPUT_DIR holds animals-299x150.rgb and cats_and_dogs.jpg.
 *     REF_DIR holds <case>.f32 (uncompressed reference masks).
 *     OUT_DIR receives <case>.f32 (this run's masks).
 *   iseg_repro --compare A.f32 B.f32
 *     Prints the same statistics for two arbitrary float32 masks.
 *
 * Built against the headers that ship with each prebuilt (vision/include/).
 * The struct layout of MpBaseOptions differs between 1.2.3 (80 bytes) and
 * 1.3.0 (144 bytes); the program only zero-initializes it and sets fields
 * that exist in both, so the same source compiles against either.
 */
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "core/base_options.h"
#include "core/common.h"
#include "core/mp_status.h"
#include "vision/core/image.h"
#include "vision/interactive_segmenter/interactive_segmenter.h"

#define RAW_W 299
#define RAW_H 150

typedef struct {
  const char* name;
  const char* input; /* "blank", "rgb" or "file" */
  enum MpBrushMode mode;
  int n_points;
  float pts[5][2];
  bool completed;
} Case;

/* Exact stroke histories from the repo's official_reference.json. */
static const Case kCases[] = {
    {"blank", "blank", MP_BRUSH_MODE_POSITIVE, 1, {{0.66f, 0.55f}}, true},
    {"raw-dog", "rgb", MP_BRUSH_MODE_POSITIVE, 1, {{0.66f, 0.55f}}, true},
    {"raw-lasso-unfinished",
     "rgb",
     MP_BRUSH_MODE_LASSO,
     4,
     {{0.52f, 0.2f}, {0.78f, 0.2f}, {0.78f, 0.98f}, {0.52f, 0.98f}},
     false},
    {"file-cat", "file", MP_BRUSH_MODE_POSITIVE, 1, {{0.27f, 0.8f}}, true},
};

static void die(const char* what, MpStatus s, char* err) {
  fprintf(stderr, "FAIL %s: status=%d %s\n", what, (int)s, err ? err : "");
  if (err) MpErrorFree(err);
  exit(1);
}

static void* read_file(const char* path, size_t* size) {
  FILE* f = fopen(path, "rb");
  if (!f) return NULL;
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  fseek(f, 0, SEEK_SET);
  void* buf = malloc(n > 0 ? (size_t)n : 1);
  if (fread(buf, 1, (size_t)n, f) != (size_t)n) {
    fclose(f);
    free(buf);
    return NULL;
  }
  fclose(f);
  *size = (size_t)n;
  return buf;
}

/* Same statistics as the Dart test: max |d|, mean |d|, |d| > 0.01, flips at
 * 0.5, plus exact-equal pixel count. */
static void stats(const char* name, const float* got, const float* want,
                  size_t n) {
  double max = 0, sum = 0;
  size_t over = 0, flips = 0, equal = 0, worst = 0;
  for (size_t i = 0; i < n; i++) {
    double d = fabs((double)got[i] - (double)want[i]);
    if (d > max) {
      max = d;
      worst = i;
    }
    sum += d;
    if (d > 0.01) over++;
    if ((got[i] >= 0.5f) != (want[i] >= 0.5f)) flips++;
    if (memcmp(&got[i], &want[i], 4) == 0) equal++;
  }
  printf(
      "ISEG %-22s n=%zu bit_identical=%zu max=%.6f mean=%.7f over0.01=%zu "
      "flips@0.5=%zu worst_idx=%zu got=%.6f want=%.6f%s\n",
      name, n, equal, max, sum / (double)n, over, flips, worst,
      n ? got[worst] : 0.0, n ? want[worst] : 0.0,
      equal == n ? "  [MATCH]" : "  [DIFFERS]");
}

static int compare_files(const char* a, const char* b) {
  size_t na = 0, nb = 0;
  float* fa = read_file(a, &na);
  float* fb = read_file(b, &nb);
  if (!fa || !fb || na != nb || na % 4) {
    fprintf(stderr, "FAIL compare: cannot read or sizes differ (%zu vs %zu)\n",
            na, nb);
    return 1;
  }
  stats(a, fa, fb, na / 4);
  return 0;
}

int main(int argc, char** argv) {
  if (argc == 4 && strcmp(argv[1], "--compare") == 0)
    return compare_files(argv[2], argv[3]);
  if (argc != 5) {
    fprintf(stderr,
            "usage: %s MODEL.task INPUT_DIR REF_DIR OUT_DIR\n"
            "       %s --compare A.f32 B.f32\n",
            argv[0], argv[0]);
    return 2;
  }
  const char *model = argv[1], *in = argv[2], *ref = argv[3], *out = argv[4];
  char path[4096];
  char* err = NULL;
  MpStatus s;

  struct MpInteractiveSegmenterOptions opts;
  memset(&opts, 0, sizeof(opts));
  opts.base_options.model_asset_path = model;
  opts.base_options.file_descriptor = -1;
  opts.base_options.delegate = MP_DELEGATE_CPU;
#ifdef HAVE_CPU_OPTS
  /* ISEG_XNN=0|1 sets cpu_use_xnnpack explicitly; ISEG_THREADS=n sets
   * cpu_num_threads. Unset leaves the zero-initialized defaults. */
  {
    const char* x = getenv("ISEG_XNN");
    const char* t = getenv("ISEG_THREADS");
    if (x) opts.base_options.cpu_use_xnnpack = atoi(x) != 0;
    if (t) opts.base_options.cpu_num_threads = atoi(t);
    printf("cpu_use_xnnpack=%d (env %s) cpu_num_threads=%d (env %s)\n",
           (int)opts.base_options.cpu_use_xnnpack, x ? x : "unset",
           opts.base_options.cpu_num_threads, t ? t : "unset");
  }
#endif
  printf("sizeof(MpBaseOptions)=%zu\n", sizeof(struct MpBaseOptions));

  MpInteractiveSegmenterPtr seg = NULL;
  s = MpInteractiveSegmenterCreate(&opts, &seg, &err);
  if (s != kMpOk) die("MpInteractiveSegmenterCreate", s, err);

  size_t rgb_size = 0;
  snprintf(path, sizeof path, "%s/animals-299x150.rgb", in);
  uint8_t* rgb = read_file(path, &rgb_size);
  if (!rgb || rgb_size != RAW_W * RAW_H * 3) {
    fprintf(stderr, "FAIL reading %s\n", path);
    return 1;
  }
  uint8_t* blank = calloc(RAW_W * RAW_H * 3, 1);

  int rc = 0;
  for (size_t c = 0; c < sizeof kCases / sizeof kCases[0]; c++) {
    const Case* k = &kCases[c];
    MpImagePtr img = NULL;
    if (strcmp(k->input, "file") == 0) {
      snprintf(path, sizeof path, "%s/cats_and_dogs.jpg", in);
      s = MpImageCreateFromFile(path, &img, &err);
    } else {
      const uint8_t* px = strcmp(k->input, "blank") == 0 ? blank : rgb;
      s = MpImageCreateFromUint8Data(kMpImageFormatSrgb, RAW_W, RAW_H, px,
                                     RAW_W * RAW_H * 3, &img, &err);
    }
    if (s != kMpOk) die("image create", s, err);
    s = MpInteractiveSegmenterSetImage(seg, img, &err);
    if (s != kMpOk) die("MpInteractiveSegmenterSetImage", s, err);

    struct MpStrokePoint pts[5];
    for (int i = 0; i < k->n_points; i++) {
      pts[i].x = k->pts[i][0];
      pts[i].y = k->pts[i][1];
    }
    struct MpStroke stroke = {k->mode, pts, (uint32_t)k->n_points,
                              k->completed};
    struct MpStrokes strokes = {&stroke, 1};
    MpImagePtr mask = NULL;
    s = MpInteractiveSegmenterSegment(seg, &strokes, &mask, &err);
    if (s != kMpOk) die("MpInteractiveSegmenterSegment", s, err);

    int w = MpImageGetWidth(mask), h = MpImageGetHeight(mask);
    int ch = MpImageGetChannels(mask);
    const float* data = NULL;
    s = MpImageDataFloat32(mask, &data, &err);
    if (s != kMpOk) die("MpImageDataFloat32", s, err);
    size_t n = (size_t)w * h * ch;

    snprintf(path, sizeof path, "%s/%s.f32", out, k->name);
    FILE* f = fopen(path, "wb");
    if (!f || fwrite(data, 4, n, f) != n) {
      fprintf(stderr, "FAIL writing %s\n", path);
      return 1;
    }
    fclose(f);

    size_t ref_size = 0;
    snprintf(path, sizeof path, "%s/%s.f32", ref, k->name);
    float* want = read_file(path, &ref_size);
    printf("mask %s: %dx%d ch=%d format=%d\n", k->name, w, h, ch,
           (int)MpImageGetFormat(mask));
    if (!want || ref_size != n * 4) {
      fprintf(stderr, "FAIL reference %s missing or wrong size\n", path);
      rc = 1;
    } else {
      stats(k->name, data, want, n);
    }
    free(want);
    MpImageFree(mask);
    MpImageFree(img);
  }

  s = MpInteractiveSegmenterClose(seg, &err);
  if (s != kMpOk) die("MpInteractiveSegmenterClose", s, err);
  free(rgb);
  free(blank);
  return rc;
}
