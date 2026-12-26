"""Test Mask Tracker against Google's Python API and C API on this host.

Installs Google's pinned official wheel for this host (core's
`releaseReferenceWheels`, MediaPipe 1.5.0, through tool/official_wheels.py),
downloads the pinned model, generates both references here
(generate_mask_tracker_reference.py with the wheel's Python API,
generate_mask_tracker_c_api_reference.py with the library the package's hook
bundles) and runs the package's Mask Tracker tests against them: references
made on the machine that runs the tests, which the package must repeat
exactly. CI runs it on the Linux x64, Linux arm64 and macOS arm64 runners.

Python only prepares the expected outputs; the tests load Google's library
through the package, as an app does. Google's Python API is itself a ctypes
wrapper over Google's C library (the wheel's own build of it), so its
reference shows that the package gives what Google's Python gives, with
Google's defaults; it is not an independent implementation of the tracker.

A generator that fails does not stop the run: the other reference and the
tests still run, so one run reports everything, and the script fails at the
end. Logs, the references and report.json are under build/ for the workflow
to upload.
"""
import json
import os
from pathlib import Path
import platform
import re
import sys

PACKAGE = Path(__file__).resolve().parents[1]
REPO = PACKAGE.parents[1]
sys.path.insert(0, str(REPO / 'packages/mediapipe-core/tool'))
from official_wheels import host_runtime, host_target, pinned_venv  # noqa: E402
from tool_helpers import run  # noqa: E402

sys.path.insert(0, str(PACKAGE / 'tool'))
from generate_mask_tracker_reference import WHEELS  # noqa: E402

TESTS = ['test/mask_tracker_api_test.dart', 'test/mask_tracker_test.dart']


def main():
    # Test names and Google's logs are UTF-8.
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    if host_target() not in ('linux/x64', 'linux/arm64', 'macos/arm64'):
        raise SystemExit(f'Mask Tracker is tested on Linux and macOS arm64, not {host_target()}.')
    evidence = REPO / 'build/ci-tmp/mask-tracker'
    reference = REPO / 'build/mask-tracker-reference'
    for folder in (evidence, reference):
        folder.mkdir(parents=True, exist_ok=True)
    for stale in reference.glob('*.json'):
        stale.unlink()
    runtime = host_runtime(WHEELS)
    python = pinned_venv(REPO / f'build/ci-tmp/official-python-{runtime["version"]}', runtime,
                         log=evidence / 'pip.log')
    failures = []

    def attempt(name, command, log, env=None, tail=25):
        try:
            return run(command, PACKAGE, evidence / log, env, tail=tail)
        except Exception as error:  # pylint: disable=broad-except
            failures.append(f'{name}: {error}')
            print(f'::error::Mask Tracker: {name} failed: {error}', flush=True)
            return None

    run(['dart', 'pub', 'get'], PACKAGE, evidence / 'pub.log')
    run(['dart', 'tool/download_models.dart', 'mask_tracker'], PACKAGE, evidence / 'model.log')
    # No model: the checks and the result copy. It also has the package's
    # hook fetch Google's library, which the C API generator reads.
    attempt('the tests that need no model',
            ['dart', 'test', TESTS[0], '--timeout', '180s', '--reporter', 'expanded'],
            'api-tests.log')
    attempt("the reference from Google's Python API",
            [python, '-B', PACKAGE / 'tool/generate_mask_tracker_reference.py',
             '--output', reference / 'official_reference.json'], 'python-reference.log',
            # Enough of the log to read what the generator says Google's API
            # offers when a call fails.
            tail=200)
    attempt("the reference from Google's C API",
            [sys.executable, '-B', PACKAGE / 'tool/generate_mask_tracker_c_api_reference.py',
             '--output', reference / 'c_api_reference.json'], 'c-api-reference.log')
    # A task's close waits for Google's usage-logging upload, so a slow reply
    # holds a test past the default 30 s.
    tests = attempt('the model tests',
                    ['dart', 'test', TESTS[1], '--timeout', '180s', '--reporter', 'expanded'],
                    'model-tests.log',
                    {**os.environ,
                     'MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR': str(reference),
                     'MEDIAPIPE_REQUIRE_MASK_TRACKER_REFERENCE': '1'})
    log = evidence / 'model-tests.log'
    text = tests if tests is not None else (
        log.read_text(encoding='utf-8', errors='replace') if log.exists() else '')
    # The test prints the largest difference from each reference.
    differences = re.findall(r'^Mask Tracker against .*$', text, re.M)
    (evidence / 'report.json').write_text(json.dumps({
        'runtime': 'mediapipe==' + runtime['version'],
        'library_sha256': runtime['library_sha256'],
        'os': platform.platform(),
        'target': host_target(),
        'tasks': ['mask_tracker'],
        'references': sorted(path.name for path in reference.glob('*.json')),
        'differences': differences,
        'failures': failures,
    }, indent=2) + '\n', encoding='utf-8')
    for line in differences:
        print(line, flush=True)
    if failures:
        raise SystemExit('Mask Tracker failed:\n  ' + '\n  '.join(failures))
    print(f"Mask Tracker passed against Google's Python API and C API "
          f'(mediapipe {runtime["version"]}): {evidence}', flush=True)


if __name__ == '__main__':
    main()
