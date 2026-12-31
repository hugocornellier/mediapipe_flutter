// The C ABI sizes and, for Mask Tracker, field offsets the vision bindings
// assume, checked against the vendored headers in
// mediapipe_core/native/include. `make test_vision` compiles it.
#include <stddef.h>

#include "components/containers/category.h"
#include "components/containers/keypoint.h"
#include "vision/core/image_processing_options.h"
#include "vision/face_detector/face_detector.h"
#include "vision/face_landmarker/face_landmarker.h"
#include "vision/interactive_segmenter/interactive_segmenter.h"
#include "vision/mask_tracker/mask_tracker.h"

static_assert(sizeof(MpStatus) == 4);
static_assert(sizeof(MpImageFormat) == 4);
static_assert(sizeof(MpRunningMode) == 4);
static_assert(sizeof(MpBaseOptions) == 144);
static_assert(sizeof(MpFaceDetectorOptions) == 176);
static_assert(sizeof(MpDetectionResult) == 16);
static_assert(sizeof(MpDetection) == 48);
static_assert(sizeof(MpCategory) == 24);
static_assert(sizeof(MpNormalizedKeypoint) == 24);
static_assert(sizeof(MpImageProcessingOptions) == 24);
static_assert(sizeof(MpFaceLandmarkerOptions) == 184);
static_assert(sizeof(MpFaceLandmarkerResult) == 48);
static_assert(sizeof(MpNormalizedLandmark) == 40);
static_assert(sizeof(MpNormalizedLandmarks) == 16);
static_assert(sizeof(MpMatrix) == 16);
static_assert(sizeof(MpBrushMode) == 4);
static_assert(sizeof(MpInteractiveSegmenterOptions) == 144);
static_assert(sizeof(MpStrokePoint) == 8);
static_assert(sizeof(MpStroke) == 24);
static_assert(sizeof(MpStrokes) == 16);
static_assert(sizeof(MpRectF) == 16);
static_assert(sizeof(MpMaskTrackerMaskType) == 4);
static_assert(sizeof(MpMaskTrackerMaskColor) == 16);
static_assert(sizeof(MpMaskTrackerTrackedObject) == 28);
static_assert(sizeof(MpMaskTrackerResult) == 72);
static_assert(sizeof(MpMaskTrackerObjectSelection) == 48);
static_assert(sizeof(MpMaskTrackerStroke) == 16);
static_assert(sizeof(MpMaskTrackerStrokeSelection) == 32);
static_assert(sizeof(MpMaskTrackerOptions) == 192);
// MpRectF lists bottom before right, the one field order here that a size
// cannot catch.
static_assert(offsetof(MpRectF, left) == 0);
static_assert(offsetof(MpRectF, top) == 4);
static_assert(offsetof(MpRectF, bottom) == 8);
static_assert(offsetof(MpRectF, right) == 12);
static_assert(offsetof(MpMaskTrackerTrackedObject, bounding_box) == 12);
static_assert(offsetof(MpMaskTrackerResult, masks) == 16);
static_assert(offsetof(MpMaskTrackerResult, roi) == 28);
static_assert(offsetof(MpMaskTrackerResult, timestamp_ms) == 64);
static_assert(offsetof(MpMaskTrackerObjectSelection, has_box) == 28);
static_assert(offsetof(MpMaskTrackerObjectSelection, box) == 32);
static_assert(offsetof(MpMaskTrackerOptions, running_mode) == 144);
static_assert(offsetof(MpMaskTrackerOptions, mask_colors) == 152);
static_assert(offsetof(MpMaskTrackerOptions, enable_roi_tracking) == 164);
static_assert(offsetof(MpMaskTrackerOptions, cache_dir) == 168);
