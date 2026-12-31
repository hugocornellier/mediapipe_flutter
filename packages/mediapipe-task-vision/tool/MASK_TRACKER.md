# Mask Tracker

`MaskTracker` wraps Google's Mask Tracker task, which MediaPipe 1.5.0 adds:
choose objects in a video with points, a box or strokes, then get each
object's mask, box and score for every frame. Google's models for it are
EdgeTAM bundles; the package pins `edgetam_S512_m2_fp16.task`
(`VisionModels.maskTracker`).

This page says what the package offers and what backs each statement: a test,
a recorded answer of Google's library, or a line of Google's sources. The
capability query, `queryMaskTrackerCapabilities()`, is the source of truth for
where the task is offered.

## What this version offers

| | |
| --- | --- |
| Targets | The CPU on Linux x64 and arm64 and on macOS arm64 (14+). Refused on Android, iOS and Windows and in browsers. |
| Delegate | CPU only. |
| Mode | Video: `trackForVideo` with increasing millisecond timestamps. No live stream mode yet. |
| Selections | `addObject` and `updateObject` (points and a box), `addObjectFromStrokes` and `updateObjectFromStrokes`, `removeObject`, `reset`, `supportsStrokes`. |
| Masks | `MaskTrackerMaskType.objectMasks` (a binary mask per object, the default), `categoryMask` (one color-coded RGBA image, with optional `maskColors`) and `none`. |

```dart
final tracker = await MaskTracker.create(
  MaskTrackerOptions(model: VisionModels.maskTracker),
);
await tracker.addObject(
  1,
  ObjectSelection(box: const RectF(left: .1, top: .2, right: .4, bottom: .6)),
);
final result = await tracker.trackForVideo(frame, timestampMilliseconds: 0);
final object = result.objects.single;
if (object.score > 0) {
  // object.mask!.values: 255 where the object is, indexed y * width + x.
}
await tracker.dispose();
```

Calls run one at a time, in call order, on the task's worker isolate. An
object added, updated or removed takes effect with the next frame tracked
after the call (Google's header, `mask_tracker.h`, on each function;
`test/mask_tracker_test.dart` queues calls without waiting for answers).

The gallery has a page for the task on the same targets
(`gallery/lib/mask_tracker_page.dart`, described in `gallery/README.md`): the
bundled clip, objects chosen with a tap or a box, play, remove and reset.

## Defaults

`MaskTrackerOptions`' defaults are Google's, and `tool/official_defaults`
checks them against quoted sources. Google's sources at the v1.5.0 tag of
github.com/google-ai-edge/mediapipe (commit `e8d09278`):

| Option | Default | Python, `mediapipe/tasks/python/vision/mask_tracker.py` | JavaScript, `mediapipe/tasks/web/vision/mask_tracker/mask_tracker.ts` |
| --- | --- | --- | --- |
| Running mode | VIDEO | line 485: `running_mode: _RunningMode = _RunningMode.VIDEO` | video only |
| Mask type | a mask per object | line 486: `mask_type: MaskTrackerMaskType = MaskTrackerMaskType.OBJECT_MASKS` | line 299: `options.maskType ?? 'OBJECT_MASKS'` |
| Mask colors | none: Google's palette | line 487: `mask_colors: Sequence[tuple[float, float, float, float]] = ()` | line 300: `options.maskColors ?? []` |
| Region-of-interest tracking | on | line 488: `enable_roi_tracking: bool = True` | line 381: `options.enableRoiTracking === false ? 0 : 1` |

The C header (`mask_tracker.h`, the comment above `MpMaskTrackerOptions`) has
no defaults: it says a zeroed struct has an invalid running mode, no masks and
no region-of-interest tracking, "both different from the C++ defaults", so the
package writes all three. Google's C and C++ implementations of the task are
not published (their paths return 404 at the tag). The palette's order (white,
red, green, blue, yellow, cyan, magenta) is in the header, at
`MP_MASK_TRACKER_MASK_TYPE_CATEGORY_MASK`.

The delegate is not in that table. Google's Python defaults to the CPU
(`mediapipe/tasks/python/core/base_options.py`, lines 127 and 128) and its
JavaScript Mask Tracker to the GPU (`mask_tracker.ts`, line 179). The
package's default is the CPU, as for every task, and the only delegate it
offers here.

## What is tested

`tool/test_mask_tracker.py` is the test CI runs on each Linux x64, Linux arm64
and macOS arm64 runner. On the runner it makes two references of one scenario
(`tool/mask_tracker_scenario.py`: six trackers on a synthetic clip, every call
the API has, every mask type, an odd frame size, a frame on which the object
is lost) and runs `test/mask_tracker_test.dart` against both, requiring every
score, box and mask pixel to be equal:

- **Google's Python API**, from the pinned 1.5.0 wheel
  (`tool/generate_mask_tracker_reference.py`). Google's Python API is itself a
  ctypes wrapper over Google's C library (`mask_tracker.py`, lines 47 to 143),
  so this shows that the package gives what Google's Python gives for the
  same calls, with Google's defaults. It is not an independent implementation
  of the tracker.
- **Google's C API**, called through ctypes structures written from Google's
  header, without the package
  (`tool/generate_mask_tracker_c_api_reference.py`). This shows that the
  bindings, the worker isolate and the result copy add or lose nothing.

What has run, on December 25, 2026, with the library the hook pins and the
pinned model, on GitHub's `ubuntu-24.04` (x64, an AMD EPYC 9V45),
`ubuntu-24.04-arm` (arm64) and `macos-15` (arm64, an Apple M1) runners, and
before that on one Linux x64 machine (an AMD EPYC 7B12 without a GPU):

- On each runner the package repeats the reference Google's Python API made
  there bit for bit: the largest difference in any score, predicted IoU, box,
  mask pixel or color-coded mask pixel was 0, for all six trackers. No
  tolerance is allowed, and a difference fails the test and prints the numbers.
- On each of the four machines the package repeats the C API reference made
  there bit for bit: the largest difference in any score, predicted IoU, box
  or mask pixel was 0, for all six trackers and for padded RGB, RGBA and BGRA
  frames and a model passed as bytes.
- `test/fixtures/mask_tracker/c_api_reference.json` is that reference. Its
  `probes` record what Google's C API answered to calls the package never
  lets through, and the tests hold the package's own checks to them (next
  section).

## Google's behavior the package relies on

Each line names what backs it. "Probe" is a recorded answer in the fixture's
`probes`, made by calling Google's C API directly (MediaPipe 1.5.0, Linux
x64); "scenario" is a step of the reference scenario, which the model test
repeats through the package.

| Behavior | Backed by |
| --- | --- |
| A selection needs a point or a box, and takes at most 8 points, a box counting as 2 | Header (`MpMaskTrackerObjectSelection`); probes "no point and no box", "nine points", "seven points and a box" (refused, status 3), "eight points", "six points and a box" (accepted) |
| A box needs left < right and top < bottom; a box without width or height is refused | Python's doc (`mask_tracker.py`, `ObjectSelection`: "Requires `left < right` and `top < bottom`"); four probes, each refused with status 3 |
| Points and boxes may reach outside the frame, and a selection may have negative points only | Probes "a point outside the frame", "a box reaching outside the frame", "negative points only" (accepted) |
| The package refuses exactly the selections Google refuses | `test/mask_tracker_api_test.dart`, "the package's checks against Google's recorded answers" |
| A timestamp must increase; `reset()` lets the next clip start at 0 | Header (`MpMaskTrackerReset`); probes "the same timestamp again", "an earlier timestamp" (status 3), "timestamp 0 after a reset"; the scenario's reset step |
| An id already tracked is refused (status 6); updating or removing an unknown id is refused (status 5) | Probes; `test/mask_tracker_test.dart`, "Google's refusals arrive as TaskExceptions" |
| One tracker takes 15 objects with this model (status 8 for the next) | Probe "one object more than the tracker takes"; the same model test |
| EdgeTAM has no stroke inputs; strokes need a positive stroke with a point | Header (`MpMaskTrackerStrokeSelection`); scenario `supportsStrokes`; probes "negative strokes only", "strokes without a point" |
| An object mask is 8-bit RGBA of the frame's size, opaque, 0 or 255 alike in red, green and blue | Header (`MP_MASK_TRACKER_MASK_TYPE_OBJECT_MASKS`); both generators assert it for every mask |
| A mask covers what the object's box says, within a pixel (0.37 at most in the reference) | The scenario's `check`; the model test, for every mask |
| A lost object has a negative score and an all-zero box; its mask is empty | Header (`MpMaskTrackerTrackedObject`) for the score and box; the scenario's step on the frame without shapes for all three |
| The category mask's background is opaque black; colors come out as 8-bit values rounded down; without colors the palette starts white, red | Header for the background and palette; scenarios `category_mask_colors` and `category_mask_palette` |
| With fewer colors than objects the colors repeat | Python's doc (`mask_tracker.py`, `mask_colors`: "Colors repeat if fewer than the number of tracked objects"); scenario `category_mask_one_color` |
| `MpImageDataUint8` returns rows without their padding, whatever `MpImageGetWidthStep` says | `image.h`; probe "a 5 x 3 RGBA image" (a step of 32 bytes for 20 bytes of pixels, data packed); `test/mask_tracker_api_test.dart` asserts the padding on its test images; scenario `odd_frame_size`, whose mask rows are padded (probe: a step of 1008 bytes for 251 pixels) |

Not shown by any test: with this model and clip, turning `enableRoiTracking`
off changed no value, so the references do not show that the option has an
effect. `test/mask_tracker_api_test.dart` checks only that it reaches Google's
options.

## Not tested, so not offered

None of these is a limit of Google's that the package has found.

- **Android, iOS and Windows.** The package has not tested the task there, so
  the capability query refuses it and the hook refuses `mask_tracker` in
  those builds' `tasks` list.
- **Any GPU.** Not tested, so the package offers the CPU only. Google's header
  also has an NPU delegate and a `cache_dir` for compiled models, which the
  package does not expose.
- **Browsers.** Google's JavaScript task "has its own Wasm binary"
  (`mask_tracker.ts` at v1.5.0, the class comment), beside the one its other
  vision tasks share. This package's browser plugin pins and loads only the
  shared one (`assets/runtime.json`, core's `assets/verified_runtime.js`), so
  `MaskTracker.create` throws `RuntimeUnavailableException` in a browser, with
  that reason.

## Left out of the API, and why

- **Live stream mode.** The other tasks run live streams on Google's VIDEO
  calls behind the package's flow limiter. Mask Tracker's `reset()` would
  have to discard the limiter's queued frame and the frame in flight, which
  the limiter cannot do yet.
- **Mask prompts, the tracking region, packed masks and raw logits**
  (`MpMaskTrackerAddObjectFromMask`, `roi` and `prev_roi`,
  `MP_MASK_TRACKER_MASK_TYPE_PACKED_BINARY_MASKS` and `_RAW_LOGITS`).
  Google's C and Python APIs have them; its JavaScript API does not
  (`mask_tracker.ts` at v1.5.0, the class comment). They are left out so that
  a browser backend can later serve the same API.
- **Rotation.** Google's call takes no image processing options, so
  `trackForVideo` has no `rotationDegrees`: pass frames upright.

`RectF` is Google's name for a normalized rectangle in its C, Python and
JavaScript Mask Tracker APIs, so the package uses it for a selection's box and
a tracked object's box, rather than core's `BoundingBox`, which is in pixels.

## The model

`edgetam_S512_m2_fp16.task` at commit `c9daf43` of
`huggingface.co/litert-community/MediaPipe-MaskTracker-EdgeTAM`: 36,718,439
bytes, SHA-256 `7db57811...`, both from a download on December 25, 2026
(`lib/models.dart` has the digest in full). Read at that commit on the same
day: the model card's metadata says `license: apache-2.0`, `LICENSE` is the
Apache License 2.0, and `NOTICE` says the weights derive from Meta's EdgeTAM
checkpoint, which builds on SAM 2 and RepViT, all three under Apache-2.0. An
app that ships the model should keep that attribution.

## Running the test

```sh
python3 -B tool/test_mask_tracker.py
```

It installs Google's pinned wheel into `build/ci-tmp/`, as the repository's
other reference jobs do. Without the wheel, the C API half runs alone:

```sh
dart tool/download_models.dart mask_tracker
dart test test/mask_tracker_api_test.dart   # also fetches Google's library
python3 -B tool/generate_mask_tracker_c_api_reference.py --output /tmp/reference/c_api_reference.json
MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR=/tmp/reference dart test test/mask_tracker_test.dart
```
