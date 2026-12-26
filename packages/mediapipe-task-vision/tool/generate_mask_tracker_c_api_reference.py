"""Record what Google's C API answers for the Mask Tracker scenario.

This is NOT a reference from Google's Python API: that one is
generate_mask_tracker_reference.py's. This tool calls the C functions of
Google's vision library directly, through ctypes structures written here from
Google's header (`vision/mask_tracker/mask_tracker.h` in
mediapipe-core/native/include), so it shares nothing with the package's Dart
bindings but the library itself. test/mask_tracker_test.dart compares the
package with its output, which shows that the bindings, the worker and the
result copying add or lose nothing.

Besides the scenario it records probes: calls the package never lets through
to Google (an empty selection, too many points, a box with its edges the
wrong way round, a timestamp that does not increase and so on), with Google's
status for each, so that the package's own checks can be held to what Google
accepts and refuses.

It needs only the Python standard library, on Linux and macOS. The library is
the one the vision package's hook downloads and pins
(`familyRuntimes['vision']` in core's family_runtimes.dart); `dart test` in
the package leaves it under `.dart_tool/`. The model is the package's pin,
from `dart tool/download_models.dart mask_tracker`.

    python3 -B tool/generate_mask_tracker_c_api_reference.py

writes test/fixtures/mask_tracker/c_api_reference.json; --output writes
elsewhere, for a reference made on the machine that runs the test.
"""
import argparse
import ctypes
import hashlib
from pathlib import Path
import platform
import re
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'mediapipe-core/tool'))
from model_pins import model_sha256  # noqa: E402
from tool_helpers import reference_json  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mask_tracker_scenario as scenario  # noqa: E402

PACKAGE = Path(__file__).resolve().parents[1]
RUNTIMES = PACKAGE.parent / 'mediapipe-core/lib/src/native_assets/family_runtimes.dart'

MP_DELEGATE_CPU = 1
MP_HOST_ENVIRONMENT_PYTHON = 3
MP_HOST_SYSTEMS = {'Linux': 1, 'Darwin': 2}
MP_RUNNING_MODE_VIDEO = 2
MP_IMAGE_FORMAT_SRGB = 1
MP_IMAGE_FORMAT_SRGBA = 2
MASK_TYPES = {'none': 0, 'objectMasks': 1, 'categoryMask': 2}


class MpBaseOptions(ctypes.Structure):
    _fields_ = [
        ('model_asset_buffer', ctypes.c_char_p),
        ('model_asset_buffer_count', ctypes.c_uint),
        ('model_asset_path', ctypes.c_char_p),
        ('file_descriptor', ctypes.c_int),
        ('delegate', ctypes.c_int),
        ('host_environment', ctypes.c_int),
        ('host_system', ctypes.c_int),
        ('host_version', ctypes.c_char_p),
        ('ca_bundle_path', ctypes.c_char_p),
        ('app_id', ctypes.c_char_p),
        ('app_version', ctypes.c_char_p),
        ('npu_dispatch_library_dir', ctypes.c_char_p),
        ('cpu_num_threads', ctypes.c_int),
        ('cpu_use_xnnpack', ctypes.c_bool),
        ('gpu_cached_kernel_path', ctypes.c_char_p),
        ('gpu_serialized_model_dir', ctypes.c_char_p),
        ('gpu_model_token', ctypes.c_char_p),
        ('gpu_backend', ctypes.c_int),
        ('litert_runtime_handle', ctypes.c_size_t),
        ('litert_gpu_accelerator_handle', ctypes.c_size_t),
        ('litert_runtime_context', ctypes.c_void_p),
    ]


class MpRectF(ctypes.Structure):
    # Google's order: bottom before right.
    _fields_ = [('left', ctypes.c_float), ('top', ctypes.c_float),
                ('bottom', ctypes.c_float), ('right', ctypes.c_float)]


class MpNormalizedKeypoint(ctypes.Structure):
    _fields_ = [('x', ctypes.c_float), ('y', ctypes.c_float),
                ('label', ctypes.c_char_p), ('score', ctypes.c_float),
                ('has_score', ctypes.c_bool)]


class MpMaskTrackerMaskColor(ctypes.Structure):
    _fields_ = [('r', ctypes.c_float), ('g', ctypes.c_float),
                ('b', ctypes.c_float), ('a', ctypes.c_float)]


class MpMaskTrackerTrackedObject(ctypes.Structure):
    _fields_ = [('id', ctypes.c_int), ('score', ctypes.c_float),
                ('iou_prediction', ctypes.c_float), ('bounding_box', MpRectF)]


class MpMaskTrackerResult(ctypes.Structure):
    _fields_ = [('objects', ctypes.POINTER(MpMaskTrackerTrackedObject)),
                ('objects_count', ctypes.c_uint32),
                ('masks', ctypes.POINTER(ctypes.c_void_p)),
                ('masks_count', ctypes.c_uint32),
                ('roi', MpRectF), ('prev_roi', MpRectF),
                ('timestamp_ms', ctypes.c_int64)]


class MpMaskTrackerObjectSelection(ctypes.Structure):
    _fields_ = [('positive_points', ctypes.POINTER(MpNormalizedKeypoint)),
                ('positive_points_count', ctypes.c_uint32),
                ('negative_points', ctypes.POINTER(MpNormalizedKeypoint)),
                ('negative_points_count', ctypes.c_uint32),
                ('has_box', ctypes.c_bool), ('box', MpRectF)]


class MpMaskTrackerStroke(ctypes.Structure):
    _fields_ = [('points', ctypes.POINTER(MpNormalizedKeypoint)),
                ('points_count', ctypes.c_uint32)]


class MpMaskTrackerStrokeSelection(ctypes.Structure):
    _fields_ = [('positive_strokes', ctypes.POINTER(MpMaskTrackerStroke)),
                ('positive_strokes_count', ctypes.c_uint32),
                ('negative_strokes', ctypes.POINTER(MpMaskTrackerStroke)),
                ('negative_strokes_count', ctypes.c_uint32)]


class MpMaskTrackerOptions(ctypes.Structure):
    _fields_ = [('base_options', MpBaseOptions),
                ('running_mode', ctypes.c_int),
                ('mask_type', ctypes.c_int),
                ('mask_colors', ctypes.POINTER(MpMaskTrackerMaskColor)),
                ('mask_colors_count', ctypes.c_uint32),
                ('enable_roi_tracking', ctypes.c_bool),
                ('cache_dir', ctypes.c_char_p),
                ('result_callback', ctypes.c_void_p),
                ('result_callback_user_data', ctypes.c_void_p)]


# The sizes tool/abi_check.cc asserts against Google's header with clang.
ABI = {MpBaseOptions: 144, MpRectF: 16, MpNormalizedKeypoint: 24,
       MpMaskTrackerMaskColor: 16, MpMaskTrackerTrackedObject: 28,
       MpMaskTrackerResult: 72, MpMaskTrackerObjectSelection: 48,
       MpMaskTrackerStroke: 16, MpMaskTrackerStrokeSelection: 32,
       MpMaskTrackerOptions: 192}


def pinned_library_sha256(target):
    """The digest core pins for Google's vision library on `target`."""
    source = RUNTIMES.read_text(encoding='utf-8')
    vision = source[source.index("'vision': {"):]
    return re.search(r"'" + re.escape(target) + r"': FamilyRuntime\(\s*'[^']+',\s*'([0-9a-f]{64})'",
                     vision).group(1)


class CApi:
    """Google's vision library, with errors raised as Python exceptions."""

    def __init__(self, path):
        self.lib = ctypes.CDLL(str(path))
        self.lib.MpErrorFree.argtypes = [ctypes.c_void_p]
        self.lib.MpErrorFree.restype = None
        self.lib.MpMaskTrackerCloseResult.restype = None
        for name in ('MpImageGetWidth', 'MpImageGetHeight', 'MpImageGetChannels',
                     'MpImageGetByteDepth', 'MpImageGetWidthStep'):
            getattr(self.lib, name).argtypes = [ctypes.c_void_p]
            getattr(self.lib, name).restype = ctypes.c_int
        self.lib.MpImageFree.argtypes = [ctypes.c_void_p]
        self.lib.MpImageFree.restype = None

    def status(self, name, *arguments):
        """Calls `name` with a trailing `char** error_msg` and returns
        Google's status (0 is kMpOk) and message."""
        function = getattr(self.lib, name)
        function.restype = ctypes.c_int
        error = ctypes.c_void_p()
        status = function(*arguments, ctypes.byref(error))
        message = ''
        if error.value:
            message = ctypes.string_at(error.value).decode('utf-8', 'replace')
            self.lib.MpErrorFree(error)
        return status, message

    def call(self, name, *arguments):
        """As `status`, but raises on a status other than kMpOk."""
        status, message = self.status(name, *arguments)
        if status != 0:
            raise RuntimeError(f'{name} returned status {status}: {message}')

    def image(self, rgb, width, height):
        out = ctypes.c_void_p()
        self.call('MpImageCreateFromUint8Data', ctypes.c_int(MP_IMAGE_FORMAT_SRGB),
                  ctypes.c_int(width), ctypes.c_int(height), rgb, ctypes.c_int(len(rgb)),
                  ctypes.byref(out))
        return out

    def rgba(self, image):
        """An 8-bit RGBA result image's pixels. Google's accessor returns the
        rows without their padding (image.h: a padded image is first copied
        into a contiguous buffer), whatever MpImageGetWidthStep says."""
        image = ctypes.c_void_p(image)
        width, height = self.lib.MpImageGetWidth(image), self.lib.MpImageGetHeight(image)
        assert self.lib.MpImageGetChannels(image) == 4, self.lib.MpImageGetChannels(image)
        assert self.lib.MpImageGetByteDepth(image) == 1, self.lib.MpImageGetByteDepth(image)
        data = ctypes.POINTER(ctypes.c_uint8)()
        self.call('MpImageDataUint8', image, ctypes.byref(data))
        return width, height, ctypes.string_at(data, width * height * 4)


def points(values):
    array = (MpNormalizedKeypoint * len(values))()
    for native, (x, y) in zip(array, values):
        native.x, native.y = x, y
    return array


def object_selection(step, keep):
    selection = MpMaskTrackerObjectSelection()
    positive, negative = points(step['positive']), points(step['negative'])
    keep += [positive, negative]
    if step['positive']:
        selection.positive_points = positive
    selection.positive_points_count = len(step['positive'])
    if step['negative']:
        selection.negative_points = negative
    selection.negative_points_count = len(step['negative'])
    if step['box']:
        selection.has_box = True
        for edge, value in step['box'].items():
            setattr(selection.box, edge, value)
    return selection


def stroke_selection(step, keep):
    def strokes(values):
        array = (MpMaskTrackerStroke * len(values))()
        for native, stroke in zip(array, values):
            native_points = points(stroke)
            keep.append(native_points)
            native.points = native_points
            native.points_count = len(stroke)
        keep.append(array)
        return array

    selection = MpMaskTrackerStrokeSelection()
    if step['positive_strokes']:
        selection.positive_strokes = strokes(step['positive_strokes'])
    selection.positive_strokes_count = len(step['positive_strokes'])
    if step['negative_strokes']:
        selection.negative_strokes = strokes(step['negative_strokes'])
    selection.negative_strokes_count = len(step['negative_strokes'])
    return selection


def rect(native):
    return {edge: native.__getattribute__(edge) for edge in ('left', 'top', 'right', 'bottom')}


def create(api, model, host_environment, mask_type='objectMasks', mask_colors=(),
           enable_roi_tracking=True):
    """A tracker on the CPU in VIDEO mode, from zeroed options but for these
    settings, as the package creates it."""
    options = MpMaskTrackerOptions()
    base = options.base_options
    base.model_asset_path = str(model).encode()
    base.file_descriptor = -1
    base.delegate = MP_DELEGATE_CPU
    base.host_environment = host_environment
    base.host_system = MP_HOST_SYSTEMS[platform.system()]
    base.host_version = platform.python_version().encode()
    options.running_mode = MP_RUNNING_MODE_VIDEO
    options.mask_type = MASK_TYPES[mask_type]
    colors = (MpMaskTrackerMaskColor * len(mask_colors))(
        *[MpMaskTrackerMaskColor(*color) for color in mask_colors])
    if mask_colors:
        options.mask_colors = colors
    options.mask_colors_count = len(mask_colors)
    options.enable_roi_tracking = enable_roi_tracking
    tracker = ctypes.c_void_p()
    api.call('MpMaskTrackerCreate', ctypes.byref(options), ctypes.byref(tracker))
    return tracker


def run_case(api, model, case, host_environment):
    frames = scenario.frame_images(case)
    tracker = create(api, model, host_environment, case['mask_type'], case['mask_colors'],
                     case['enable_roi_tracking'])
    steps = []
    try:
        for step in case['steps']:
            step = dict(step)
            keep = []
            call, object_id = step['call'], ctypes.c_int(step.get('id', 0))
            if call in ('addObject', 'updateObject'):
                selection = object_selection(step, keep)
                api.call('MpMaskTrackerAddObject' if call == 'addObject'
                         else 'MpMaskTrackerUpdateObject',
                         tracker, object_id, ctypes.byref(selection))
            elif call in ('addObjectFromStrokes', 'updateObjectFromStrokes'):
                selection = stroke_selection(step, keep)
                api.call('MpMaskTrackerAddObjectFromStrokes' if call == 'addObjectFromStrokes'
                         else 'MpMaskTrackerUpdateObjectFromStrokes',
                         tracker, object_id, ctypes.byref(selection))
            elif call == 'removeObject':
                api.call('MpMaskTrackerRemoveObject', tracker, object_id)
            elif call == 'reset':
                api.call('MpMaskTrackerReset', tracker)
            elif call == 'supportsStrokes':
                supported = ctypes.c_bool()
                api.call('MpMaskTrackerSupportsStrokes', tracker, ctypes.byref(supported))
                step['supported'] = supported.value
            elif call == 'track':
                step['result'] = track(api, tracker, case, frames[step['frame']],
                                       step['timestamp'])
            else:
                raise ValueError(call)
            steps.append(step)
    finally:
        api.call('MpMaskTrackerClose', tracker)
    return {**case, 'steps': steps}


def track(api, tracker, case, rgb, timestamp):
    width, height = case['frame_size']
    image = api.image(rgb, width, height)
    result = MpMaskTrackerResult()
    try:
        api.call('MpMaskTrackerTrackForVideo', tracker, image, ctypes.c_int64(timestamp),
                 ctypes.byref(result))
    finally:
        api.lib.MpImageFree(image)
    try:
        per_object = case['mask_type'] == 'objectMasks'
        if per_object:
            assert result.masks_count == result.objects_count
        elif case['mask_type'] == 'none':
            assert result.masks_count == 0
        objects = []
        for index in range(result.objects_count):
            native = result.objects[index]
            mask = None
            if per_object:
                width, height, rgba = api.rgba(result.masks[index])
                # Google documents the red channel as the mask; the fixture
                # keeps only that, after checking the image is what the
                # header says: opaque, gray, 0 or 255.
                red = rgba[0::4]
                assert red == rgba[1::4] == rgba[2::4], 'mask channels differ'
                assert set(rgba[3::4]) == {255} and set(red) <= {0, 255}
                mask = {'width': width, 'height': height,
                        'foreground': red.count(255), **scenario.packed(red)}
            objects.append({'id': native.id, 'score': native.score,
                            'iou_prediction': native.iou_prediction,
                            'bounding_box': rect(native.bounding_box), 'mask': mask})
        category = None
        if case['mask_type'] == 'categoryMask' and result.masks_count:
            assert result.masks_count == 1
            width, height, rgba = api.rgba(result.masks[0])
            category = {'width': width, 'height': height, **scenario.packed(rgba)}
        return {'timestamp': result.timestamp_ms, 'width': width, 'height': height,
                'objects': objects, 'category_mask': category}
    finally:
        api.lib.MpMaskTrackerCloseResult(ctypes.byref(result))


def probes(api, model, host_environment):
    """What Google's C API says to calls the package never lets through, and
    how it lays out the rows of its images."""
    def answer(status, message):
        return {'status': status, 'refused': status != 0, 'message': message}

    def frame(tracker, index, timestamp):
        image = api.image(scenario.frame(index), scenario.WIDTH, scenario.HEIGHT)
        result = MpMaskTrackerResult()
        try:
            status, message = api.status('MpMaskTrackerTrackForVideo', tracker, image,
                                         ctypes.c_int64(timestamp), ctypes.byref(result))
        finally:
            api.lib.MpImageFree(image)
        if status == 0:
            api.lib.MpMaskTrackerCloseResult(ctypes.byref(result))
        return answer(status, message)

    report = {'selections': [], 'strokes': [], 'objects': [], 'timestamps': [], 'rows': {}}
    tracker = create(api, model, host_environment)
    try:
        for index, probe in enumerate(scenario.SELECTION_PROBES):
            keep = []
            selection = object_selection(probe, keep)
            report['selections'].append({**probe, **answer(*api.status(
                'MpMaskTrackerAddObject', tracker, ctypes.c_int(100 + index),
                ctypes.byref(selection)))})
        for index, probe in enumerate(scenario.STROKE_PROBES):
            keep = []
            selection = stroke_selection(probe, keep)
            report['strokes'].append({**probe, **answer(*api.status(
                'MpMaskTrackerAddObjectFromStrokes', tracker, ctypes.c_int(200 + index),
                ctypes.byref(selection)))})
        # The accepted selections track without an error.
        report['timestamps'].append({'name': 'a first frame at 10', **frame(tracker, 0, 10)})
        report['timestamps'].append({'name': 'the same timestamp again', **frame(tracker, 1, 10)})
        report['timestamps'].append({'name': 'an earlier timestamp', **frame(tracker, 1, 5)})
        report['timestamps'].append({'name': 'a later timestamp after the two refusals',
                                     **frame(tracker, 1, 20)})
        api.call('MpMaskTrackerReset', tracker)
        report['timestamps'].append({'name': 'timestamp 0 after a reset', **frame(tracker, 0, 0)})
        keep = []
        point = object_selection({'positive': [[0.27, 0.42]], 'negative': [], 'box': None}, keep)

        def add(object_id):
            return answer(*api.status('MpMaskTrackerAddObject', tracker, ctypes.c_int(object_id),
                                      ctypes.byref(point)))

        report['objects'].append({'name': 'a new id', **add(1)})
        report['objects'].append({'name': 'an id already tracked', **add(1)})
        report['objects'].append({'name': 'updating an id that is not tracked', **answer(
            *api.status('MpMaskTrackerUpdateObject', tracker, ctypes.c_int(77),
                        ctypes.byref(point)))})
        report['objects'].append({'name': 'removing an id that is not tracked', **answer(
            *api.status('MpMaskTrackerRemoveObject', tracker, ctypes.c_int(77)))})
        report['objects'].append({'name': 'a negative id', **add(-5)})
        # How many objects one tracker takes: ids are added until one fails.
        accepted, last = 2, None
        for object_id in range(300, 364):
            last = add(object_id)
            if last['refused']:
                break
            accepted += 1
        report['objects'].append({'name': 'one object more than the tracker takes',
                                  'accepted_before': accepted, **last})
    finally:
        api.call('MpMaskTrackerClose', tracker)

    # Rows: an RGBA image 5 pixels wide, and the object mask of a 251-pixel
    # frame. `width_step` is what MpImageGetWidthStep reports; `packed` is
    # whether MpImageDataUint8 nevertheless returned 4 * width bytes a row.
    width, height = 5, 3
    data = bytes((7 * i + 3) % 256 for i in range(width * height * 4))
    image = ctypes.c_void_p()
    api.call('MpImageCreateFromUint8Data', ctypes.c_int(MP_IMAGE_FORMAT_SRGBA),
             ctypes.c_int(width), ctypes.c_int(height), data, ctypes.c_int(len(data)),
             ctypes.byref(image))
    try:
        pointer = ctypes.POINTER(ctypes.c_uint8)()
        api.call('MpImageDataUint8', image, ctypes.byref(pointer))
        report['rows']['a 5 x 3 RGBA image'] = {
            'width': width, 'width_step': api.lib.MpImageGetWidthStep(image),
            'packed': ctypes.string_at(pointer, len(data)) == data}
    finally:
        api.lib.MpImageFree(image)
    odd_width, odd_height = 251, 189
    tracker = create(api, model, host_environment)
    try:
        keep = []
        point = object_selection({'positive': [[0.28, 0.42]], 'negative': [], 'box': None}, keep)
        api.call('MpMaskTrackerAddObject', tracker, ctypes.c_int(1), ctypes.byref(point))
        image = api.image(scenario.frame(0, odd_width, odd_height), odd_width, odd_height)
        result = MpMaskTrackerResult()
        try:
            api.call('MpMaskTrackerTrackForVideo', tracker, image, ctypes.c_int64(0),
                     ctypes.byref(result))
        finally:
            api.lib.MpImageFree(image)
        try:
            report['rows']['the object mask of a 251 x 189 frame'] = {
                'width': api.lib.MpImageGetWidth(ctypes.c_void_p(result.masks[0])),
                'width_step': api.lib.MpImageGetWidthStep(ctypes.c_void_p(result.masks[0]))}
        finally:
            api.lib.MpMaskTrackerCloseResult(ctypes.byref(result))
    finally:
        api.call('MpMaskTrackerClose', tracker)
    return report


def check_probes(report):
    """Fails unless the probes show what the package's checks and documents
    rely on; the values themselves are the reference's."""
    def refused(group, name):
        return next(p for p in report[group] if p['name'] == name)['refused']

    # The header's limits: a point or a box, and at most 8 points, a box
    # counting as 2.
    assert refused('selections', 'no point and no box')
    assert not refused('selections', 'eight points')
    assert refused('selections', 'nine points')
    assert not refused('selections', 'six points and a box')
    assert refused('selections', 'seven points and a box')
    assert not refused('timestamps', 'a first frame at 10')
    assert refused('timestamps', 'the same timestamp again')
    assert refused('timestamps', 'an earlier timestamp')
    assert not refused('timestamps', 'a later timestamp after the two refusals')
    assert not refused('timestamps', 'timestamp 0 after a reset')
    assert not refused('objects', 'a new id') and refused('objects', 'an id already tracked')
    # The 5-pixel image's rows are padded, and the accessor removes the
    # padding: the case that shows a reader must not use the width step.
    row = report['rows']['a 5 x 3 RGBA image']
    assert row['width_step'] > 4 * row['width'] and row['packed'], row
    # So are the rows of the odd-sized frame's mask, which is why the
    # scenario has that case.
    row = report['rows']['the object mask of a 251 x 189 frame']
    assert row['width_step'] > 4 * row['width'], row


def cpu_model():
    """The host CPU's name: XNNPACK picks its kernels by CPU, so the test
    holds another CPU to this reference less strictly."""
    cpuinfo = Path('/proc/cpuinfo')
    if cpuinfo.is_file():
        for line in cpuinfo.read_text().splitlines():
            if line.startswith('model name'):
                return line.split(':', 1)[1].strip()
    if platform.system() == 'Darwin':
        return subprocess.run(['sysctl', '-n', 'machdep.cpu.brand_string'], check=True,
                              capture_output=True, text=True).stdout.strip()
    return platform.processor() or platform.machine()


def host():
    """This host's build target and the file name of Google's library for
    it."""
    key = (platform.system(), platform.machine().lower())
    if key in (('Linux', 'x86_64'), ('Linux', 'amd64')):
        return 'linux/x64', 'libmediapipe_tasks_vision.so'
    if key == ('Linux', 'aarch64'):
        return 'linux/arm64', 'libmediapipe_tasks_vision.so'
    if key == ('Darwin', 'arm64'):
        return 'macos/arm64', 'libmediapipe_tasks_vision.dylib'
    raise SystemExit(f'No vision library is read here for {key}.')


def hook_library(target, name):
    """The pinned library where the package's hook left it under
    .dart_tool/, found by its digest."""
    pinned = pinned_library_sha256(target)
    for path in sorted((PACKAGE / '.dart_tool').rglob(name)):
        if path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == pinned:
            return path
    raise SystemExit(f'No {name} with digest {pinned} under {PACKAGE / ".dart_tool"}; '
                     'run `dart test test/mask_tracker_api_test.dart` first.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--library', type=Path,
                        help="Google's pinned vision library; by default the copy the "
                             "package's hook left under .dart_tool/")
    parser.add_argument('--model', type=Path, default=PACKAGE / 'models' / scenario.MODEL)
    parser.add_argument('--output', type=Path,
                        default=PACKAGE / 'test/fixtures/mask_tracker/c_api_reference.json')
    parser.add_argument('--host-environment', type=int, default=MP_HOST_ENVIRONMENT_PYTHON,
                        help=argparse.SUPPRESS)
    args = parser.parse_args()
    target, name = host()
    for structure, size in ABI.items():
        assert ctypes.sizeof(structure) == size, (structure.__name__, ctypes.sizeof(structure))
    library = args.library or hook_library(target, name)
    library_sha256 = hashlib.sha256(library.read_bytes()).hexdigest()
    assert library_sha256 == pinned_library_sha256(target), library_sha256
    model_digest = hashlib.sha256(args.model.read_bytes()).hexdigest()
    assert model_digest == model_sha256(scenario.MODEL), model_digest
    api = CApi(library)
    cases = [run_case(api, args.model, case, args.host_environment)
             for case in scenario.CASES]
    version = re.search(r"^const familyRuntimeVersion = '([^']+)';",
                        RUNTIMES.read_text(encoding='utf-8'), re.M).group(1)
    report = {
        'source': "Google's C API (MpMaskTracker*), called through ctypes; not Google's Python API",
        'runtime': f'{name} {version}',
        'library_sha256': library_sha256,
        'model': scenario.MODEL,
        'model_sha256': model_digest,
        'delegate': 'CPU',
        'host': {'target': target, 'cpu': cpu_model()},
        'frames': scenario.frames_report(),
        'cases': cases,
        'probes': probes(api, args.model, args.host_environment),
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(reference_json(report) + '\n')
    print(f'Wrote {args.output}')
    # After the file is written, so a run whose answers fail the checks still
    # leaves them to read.
    scenario.check(cases)
    check_probes(report['probes'])


if __name__ == '__main__':
    main()
