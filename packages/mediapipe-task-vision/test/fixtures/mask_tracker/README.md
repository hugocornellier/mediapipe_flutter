# Mask Tracker references

References of one scenario, which `test/mask_tracker_test.dart` compares the
package with. The scenario is `tool/mask_tracker_scenario.py`: a synthetic
clip and the calls made on it. Two generators run it and write the same JSON
layout.

| File | From | State |
| --- | --- | --- |
| `c_api_reference.json` | Google's C API, called through ctypes without this package: `tool/generate_mask_tracker_c_api_reference.py` | Checked in. |
| `official_reference.json` | Google's Python API from its 1.5.0 wheel: `tool/generate_mask_tracker_reference.py` | Not checked in. CI makes it on each runner (`tool/test_mask_tracker.py`); without it the test that reads it is skipped. |

Neither is an independent implementation of the tracker. The C API reference
comes from the same library the package loads, and shows that the package's
bindings, worker isolate and result copy add or lose nothing. Google's Python
API is a ctypes wrapper over Google's C library too (the wheel's build of
it), and shows that the package gives what Google's Python gives for the same
calls. On GitHub's Linux x64, Linux arm64 and macOS arm64 runners the package
repeats both references made on the runner bit for bit (December 25, 2026).

## The clip

Seven frames of 256 x 192 RGB pixels, made with integer arithmetic so that the
Python tools and the Dart test build the same bytes (the JSON records each
frame's SHA-256, which the test checks). Six have a textured background, a
red disc moving 6 pixels right a frame, a cyan square moving 4 pixels down a
frame and a yellow rectangle that stays put; the seventh is one flat color,
on which a tracked object is lost. No file holds the frames. One case uses
the clip's top left 251 x 189 pixels, whose mask rows Google pads (the
probes record a width step of 1008 bytes for 251 pixels).

## The cases

Each case is one tracker; `steps` lists its calls in order, and each `track`
step holds Google's answer: every object's id, score, predicted IoU and box,
and its mask (the red channel of Google's RGBA mask, gzip-compressed and
base64-encoded, with its SHA-256), or the color-coded mask.

- `object_masks`: `supportsStrokes`; an object by a box and one by a positive
  and a negative point, followed for four frames; `updateObject`,
  `removeObject`, `addObjectFromStrokes`; then `reset`, a clip that starts at
  timestamp 0 again, `updateObjectFromStrokes`, and the flat frame, on which
  the object is lost.
- `category_mask_colors`: a frame before any object (no mask), then two
  objects in two given colors.
- `category_mask_palette`: the same objects in Google's own palette.
- `category_mask_one_color`: two objects and one color, which both get.
- `no_masks_no_roi_tracking`: `MaskTrackerMaskType.none` with
  region-of-interest tracking off.
- `odd_frame_size`: object masks on the 251 x 189 frames.

Both generators write their file and then stop with an error unless the
answers show that every kind of call took effect (`check` in the scenario:
the boxes follow the disc and the square, the update and the strokes move an
object to another shape, the removed object is gone, the reset leaves only
the new object, the lost object has a negative score, an all-zero box and an
empty mask, the colors are the ones given, and every mask covers what its box
says within a pixel), so a wrapper that dropped or misread a call could not
still match.

## The probes

`c_api_reference.json` also has `probes`: calls made on Google's C API alone,
each with Google's status and message. The package checks selections and
timestamps before they reach Google, so no test through the package can show
what Google itself would say to them.

- `selections`: twelve selections added with `MpMaskTrackerAddObject`, among
  them none at all, eight and nine points, a box with six and with seven
  points, boxes with their edges the wrong way round or without area, and
  points and a box outside the frame.
- `strokes`: strokes without a point, negative strokes only, a one-point
  stroke.
- `timestamps`: a repeated and an earlier timestamp, and timestamp 0 after a
  reset.
- `objects`: an id added twice, an unknown id updated and removed, a negative
  id, and ids added until one is refused.
- `rows`: the width step Google reports for a 5 x 3 RGBA image and for the
  mask of a 251 x 189 frame, and whether the pixel accessor returned the
  5 x 3 image's rows without their padding.

`test/mask_tracker_api_test.dart` requires the package's own checks to refuse
exactly the recorded selections and timestamps Google refused.

## How `c_api_reference.json` was made

On December 25, 2026, on Linux x64 (an AMD EPYC 7B12, no GPU), from the
package folder:

```sh
dart tool/download_models.dart mask_tracker
dart test test/mask_tracker_api_test.dart   # the hook fetches Google's library
python3 -B tool/generate_mask_tracker_c_api_reference.py
```

The tool needs only Python's standard library. It refuses a library other
than the one core pins for the host (MediaPipe 1.5.0's
`libmediapipe_tasks_vision.so`, SHA-256 `63c66d37...`, found under
`.dart_tool/`) and a model other than `VisionModels.maskTracker`
(`edgetam_S512_m2_fp16.task`, SHA-256 `7db57811...`); the JSON records both
digests in full. It creates each tracker on the CPU delegate in VIDEO mode
with zero-initialized options but for the case's settings, as the package
does. Three runs wrote the same file byte for byte, also when the options
named Flutter instead of Python as the host environment.

## How strictly the test compares

- **A reference made on the machine that runs the test: equality.**
  `MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR` names a folder of such references,
  and CI always has one of each kind. Every score, predicted IoU and box must
  be equal and every mask pixel the same. Measured for the C API reference on
  the machine above: the largest difference of each kind was 0 in every run,
  for all six cases and for padded RGB, RGBA and BGRA input. For Google's
  Python API it is not measured; the same rule applies, and a failure prints
  the largest difference of each kind and where the first one was.
- **The checked-in C API reference on the CPU it was made on** (recognized by
  `/proc/cpuinfo`'s model name): equality too.
- **The checked-in C API reference on another CPU, with no reference made
  there: sanity bounds, not tolerances.** Google's CPU inference picks its
  kernels by CPU, so other CPUs may give other values; none has run the task.
  There the test only checks that the same objects are tracked or lost, that
  boxes are within 0.02 and predicted IoUs within 0.05, and that masks overlap
  the reference's with an intersection over union of at least 0.95. These
  numbers are not measured, and the test's output says so. Only a developer
  running the suite without a same-machine reference gets them.
- **On every host:** each tracked object's mask covers what Google's box for
  it says, within one pixel. The reference's own masks and boxes differ by
  0.37 pixels at most.
