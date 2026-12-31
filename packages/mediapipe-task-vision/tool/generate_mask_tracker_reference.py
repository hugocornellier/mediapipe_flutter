"""Generate the Mask Tracker reference through Google's unmodified Python API.

It runs Google's release wheel pinned for this host (core's
`releaseReferenceWheels`, MediaPipe 1.5.0, through tool/official_wheels.py)
on the scenario in mask_tracker_scenario.py: a synthetic six-frame clip, on
which objects are added by box, points and strokes, updated, removed and
reset, with each mask type. It writes
test/fixtures/mask_tracker/official_reference.json, which
test/mask_tracker_test.dart compares the package with; that test is skipped
while the file is absent.

Run it in a Python environment that holds the pinned wheel, after
`dart tool/download_models.dart mask_tracker`; tool/test_mask_tracker.py does
both and then runs the test, as CI does on each runner:

    python3 -B tool/generate_mask_tracker_reference.py

--python-package-root may point at an extracted, checksum-verified copy of the
wheel instead. The tool refuses another native library or model than the
pinned ones. Ordinary Dart tests need neither Python nor network access.

It follows Google's API as its source at the v1.5.0 tag reads
(mediapipe/tasks/python/vision/mask_tracker.py). When a call fails all the
same, it prints what the object in hand offers, so one run says what to fix.
"""
import argparse
import dataclasses
import hashlib
import importlib
import os
from pathlib import Path
import platform
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'mediapipe-core/tool'))
from official_wheels import host_runtime, host_target  # noqa: E402
from model_pins import model_sha256  # noqa: E402
from tool_helpers import reference_json  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mask_tracker_scenario as scenario  # noqa: E402

WHEELS = 'releaseReferenceWheels'
PACKAGE = Path(__file__).resolve().parents[1]
# The model pin the package itself uses (VisionModels.maskTracker).
MODEL_SHA256 = model_sha256(scenario.MODEL)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def cpu_model():
    """The host CPU's name: XNNPACK picks its kernels by CPU, so the test
    holds another CPU to this reference less strictly."""
    cpuinfo = Path('/proc/cpuinfo')
    if cpuinfo.is_file():
        for line in cpuinfo.read_text().splitlines():
            if line.startswith('model name'):
                return line.split(':', 1)[1].strip()
    return platform.processor() or platform.machine()


def describe(name, value):
    """Prints what `value` is and offers, for the log of a failed run. Never
    raises: the failure being reported must stay the one that is raised."""
    try:
        print(f'--- {name}: {type(value).__module__}.{type(value).__qualname__}', flush=True)
        if dataclasses.is_dataclass(value):
            fields = [f'{field.name}: {field.type}' for field in dataclasses.fields(value)]
            print(f'    dataclass fields: {fields}', flush=True)
        print(f'    public names: {[item for item in dir(value) if not item.startswith("_")]}',
              flush=True)
        print(f'    repr: {repr(value)[:600]}', flush=True)
    except Exception as error:  # pylint: disable=broad-except
        print(f'    could not describe {name}: {error!r}', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--python-package-root', type=Path)
    parser.add_argument('--output', type=Path,
                        default=PACKAGE / 'test/fixtures/mask_tracker/official_reference.json')
    args = parser.parse_args()
    if args.python_package_root:
        sys.path.insert(0, str(args.python_package_root.resolve()))
    os.environ.setdefault('MPLCONFIGDIR', str(PACKAGE / 'build/matplotlib'))
    import mediapipe as mp
    import numpy as np
    # By full name: Google's vision package deletes its `mask_tracker`
    # attribute after re-exporting the classes (vision/__init__.py).
    api = importlib.import_module('mediapipe.tasks.python.vision.mask_tracker')
    keypoint_module = importlib.import_module(
        'mediapipe.tasks.python.components.containers.keypoint')
    rect_module = importlib.import_module('mediapipe.tasks.python.components.containers.rect')
    print(f'mediapipe {mp.__version__} from {Path(mp.__file__).parent}', flush=True)
    print(f'mask_tracker offers: {[n for n in dir(api) if not n.startswith("_")]}', flush=True)

    runtime = host_runtime(WHEELS)
    assert mp.__version__ == runtime['version'], mp.__version__
    library = Path(mp.__file__).parent / 'tasks/c' / runtime['library']
    assert digest(library.read_bytes()) == runtime['library_sha256']
    model = PACKAGE / 'models' / scenario.MODEL
    assert digest(model.read_bytes()) == MODEL_SHA256

    def images(case):
        width, height = case['frame_size']
        return [mp.Image(image_format=mp.ImageFormat.SRGB,
                         data=np.frombuffer(rgb, dtype=np.uint8).reshape(
                             height, width, 3).copy())
                for rgb in scenario.frame_images(case)]

    mask_types = {'none': api.MaskTrackerMaskType.NONE,
                  'objectMasks': api.MaskTrackerMaskType.OBJECT_MASKS,
                  'categoryMask': api.MaskTrackerMaskType.CATEGORY_MASK}

    def points(values):
        return [keypoint_module.NormalizedKeypoint(x=x, y=y) for x, y in values]

    def object_selection(step):
        box = step['box']
        return api.ObjectSelection(
            positive_points=points(step['positive']),
            negative_points=points(step['negative']),
            box=None if box is None else rect_module.RectF(
                left=box['left'], top=box['top'], right=box['right'], bottom=box['bottom']))

    def stroke_selection(step):
        return api.StrokeSelection(
            positive_strokes=[api.Stroke(points=points(s)) for s in step['positive_strokes']],
            negative_strokes=[api.Stroke(points=points(s)) for s in step['negative_strokes']])

    def rgba(image):
        try:
            pixels = np.ascontiguousarray(image.numpy_view())
            assert pixels.dtype == np.uint8 and pixels.ndim == 3 and pixels.shape[2] == 4, (
                pixels.dtype, pixels.shape)
        except Exception:
            describe('a result mask', image)
            raise
        return pixels

    def track(tracker, case, frames, step):
        result = tracker.track_for_video(frames[step['frame']], step['timestamp'])
        try:
            return summary(case, result)
        except Exception:
            describe('the result of track_for_video', result)
            for tracked in getattr(result, 'objects', [])[:1]:
                describe('its first object', tracked)
                describe("that object's bounding_box", getattr(tracked, 'bounding_box', None))
            raise

    def summary(case, result):
        width, height = case['frame_size']
        per_object = case['mask_type'] == 'objectMasks'
        if per_object:
            assert len(result.masks) == len(result.objects)
        elif case['mask_type'] == 'none':
            assert len(result.masks) == 0
        objects = []
        for index, tracked in enumerate(result.objects):
            mask = None
            if per_object:
                pixels = rgba(result.masks[index])
                # Google documents the red channel as the mask; the fixture
                # keeps only that, after checking the image is what the
                # header says: opaque, gray, 0 or 255.
                red = pixels[:, :, 0]
                assert (pixels[:, :, 1] == red).all() and (pixels[:, :, 2] == red).all()
                assert (pixels[:, :, 3] == 255).all() and np.isin(red, (0, 255)).all()
                mask = {'width': int(pixels.shape[1]), 'height': int(pixels.shape[0]),
                        'foreground': int((red == 255).sum()),
                        **scenario.packed(red.tobytes())}
            box = tracked.bounding_box
            objects.append({
                'id': int(tracked.id), 'score': float(tracked.score),
                'iou_prediction': float(tracked.iou_prediction),
                'bounding_box': {'left': float(box.left), 'top': float(box.top),
                                 'right': float(box.right), 'bottom': float(box.bottom)},
                'mask': mask})
        category = None
        if case['mask_type'] == 'categoryMask' and result.masks:
            assert len(result.masks) == 1
            pixels = rgba(result.masks[0])
            category = {'width': int(pixels.shape[1]), 'height': int(pixels.shape[0]),
                        **scenario.packed(pixels.tobytes())}
        return {'timestamp': int(result.timestamp_ms), 'width': width, 'height': height,
                'objects': objects, 'category_mask': category}

    def run_case(case):
        # Google's Python defaults to VIDEO mode, the only one the package
        # uses.
        try:
            options = api.MaskTrackerOptions(
                base_options=mp.tasks.BaseOptions(
                    model_asset_path=str(model), delegate=mp.tasks.BaseOptions.Delegate.CPU),
                mask_type=mask_types[case['mask_type']],
                mask_colors=[tuple(color) for color in case['mask_colors']],
                enable_roi_tracking=case['enable_roi_tracking'])
            tracker = api.MaskTracker.create_from_options(options)
        except Exception:
            describe('MaskTrackerOptions', api.MaskTrackerOptions)
            describe('MaskTracker', api.MaskTracker)
            describe('mediapipe.tasks', getattr(mp, 'tasks', None))
            raise
        frames = images(case)
        steps = []
        try:
            for step in case['steps']:
                step = dict(step)
                call = step['call']
                try:
                    run_step(tracker, case, frames, step)
                except Exception:
                    print(f'{case["name"]}: {call} failed; the step was {step}', flush=True)
                    describe('the tracker', tracker)
                    for name in ('ObjectSelection', 'StrokeSelection', 'Stroke'):
                        describe(name, getattr(api, name, None))
                    describe('NormalizedKeypoint',
                             getattr(keypoint_module, 'NormalizedKeypoint', None))
                    describe('RectF', getattr(rect_module, 'RectF', None))
                    raise
                steps.append(step)
                print(case['name'], call, flush=True)
        finally:
            tracker.close()
        return {**case, 'steps': steps}

    def run_step(tracker, case, frames, step):
        call = step['call']
        if call == 'addObject':
            tracker.add_object(step['id'], object_selection(step))
        elif call == 'updateObject':
            tracker.update_object(step['id'], object_selection(step))
        elif call == 'addObjectFromStrokes':
            tracker.add_object_from_strokes(step['id'], stroke_selection(step))
        elif call == 'updateObjectFromStrokes':
            tracker.update_object_from_strokes(step['id'], stroke_selection(step))
        elif call == 'removeObject':
            tracker.remove_object(step['id'])
        elif call == 'reset':
            tracker.reset()
        elif call == 'supportsStrokes':
            # A property in the 1.5.0 wheel, not a method.
            supported = tracker.supports_strokes
            if not isinstance(supported, bool):
                raise TypeError(f'supports_strokes is {type(supported).__name__}, not a bool')
            step['supported'] = supported
        elif call == 'track':
            step['result'] = track(tracker, case, frames, step)
        else:
            raise ValueError(call)

    cases = [run_case(case) for case in scenario.CASES]
    report = {
        'source': "Google's Python API (mediapipe.tasks.python.vision.mask_tracker)",
        'runtime': 'mediapipe==' + runtime['version'],
        'library_sha256': runtime['library_sha256'],
        'model': scenario.MODEL,
        'model_sha256': MODEL_SHA256,
        'delegate': 'CPU',
        'host': {'target': host_target(), 'cpu': cpu_model()},
        'frames': scenario.frames_report(),
        'cases': cases,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(reference_json(report) + '\n')
    print(f'Wrote {args.output}')
    # After the file is written, so a run whose answers fail the scenario's
    # checks still leaves them to read.
    scenario.check(cases)


if __name__ == '__main__':
    main()
