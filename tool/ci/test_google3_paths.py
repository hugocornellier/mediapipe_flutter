"""Unit tests for the google3-owned path split:
python3 -B -m unittest tool/ci/test_google3_paths.py
"""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import google3_paths  # noqa: E402


class Google3PathsTest(unittest.TestCase):
    def test_package_files_are_owned(self):
        for path in (
            'packages/mediapipe-core/pubspec.yaml',
            'packages/mediapipe-core/lib/src/native_assets/family_runtimes.dart',
            'packages/mediapipe-task-vision/test/landmark_tasks_test.dart',
            'packages/mediapipe-task-text/CHANGELOG.md',
            'packages/mediapipe-core/README.md',
        ):
            self.assertTrue(google3_paths.is_google3_owned(path), path)

    def test_files_outside_packages_are_github_only(self):
        for path in (
            'README.md',
            'CONTRIBUTING.md',
            '.github/workflows/main.yaml',
            'gallery/lib/live/task_models.dart',
            'tool/check_repository.py',
            'samples/README.md',
            'packages',
            'packagesX/file',
        ):
            self.assertFalse(google3_paths.is_google3_owned(path), path)

    def test_excluded_package_files_are_github_only(self):
        for path in (
            'packages/mediapipe-core/NOTICE',
            'packages/mediapipe-task-vision/NOTICE',
            'packages/mediapipe-core/third_party/NOTICE',
            'packages/mediapipe-core/third_party/README.md',
            'packages/mediapipe-task-vision/android/build.gradle',
        ):
            self.assertFalse(google3_paths.is_google3_owned(path), path)

    def test_single_star_stays_within_one_segment(self):
        # packages/*/NOTICE names each package's own NOTICE, not a deeper one.
        self.assertTrue(google3_paths.is_google3_owned(
            'packages/mediapipe-task-vision/third_party/NOTICE'))
        self.assertTrue(google3_paths.is_google3_owned(
            'packages/mediapipe-core/NOTICE.md'))

    def test_the_0_6_0_halves_split_as_they_landed(self):
        # The export (a47d92de) and the GitHub half (#101) of 0.6.0.
        owned, github = google3_paths.split_paths([
            '.github/workflows/main.yaml',
            'packages/mediapipe-core/NOTICE',
            'packages/mediapipe-core/README.md',
            'README.md',
            'packages/mediapipe-task-vision/android/build.gradle',
            'packages/mediapipe-task-vision/lib/mediapipe_vision.dart',
        ])
        self.assertEqual(owned, [
            'packages/mediapipe-core/README.md',
            'packages/mediapipe-task-vision/lib/mediapipe_vision.dart',
        ])
        self.assertEqual(github, [
            '.github/workflows/main.yaml',
            'README.md',
            'packages/mediapipe-core/NOTICE',
            'packages/mediapipe-task-vision/android/build.gradle',
        ])

    def test_integrate_label_matches_copybara_format(self):
        self.assertEqual(
            google3_paths.integrate_label(
                'https://github.com/google/flutter-mediapipe/pull/101',
                'hcornellier:release/0.6.0-github-files',
                'ef42bf31b0ae6acd3edfe991937783e58006198c'),
            'COPYBARA_INTEGRATE_REVIEW='
            'https://github.com/google/flutter-mediapipe/pull/101 from '
            'hcornellier:release/0.6.0-github-files '
            'ef42bf31b0ae6acd3edfe991937783e58006198c')

    def test_report_for_github_only_change(self):
        text = google3_paths.report([], ['README.md'])
        self.assertIn('can be merged on GitHub', text)
        self.assertNotIn('COPYBARA_INTEGRATE_REVIEW', text)

    def test_report_for_mixed_change_gives_the_label(self):
        text = google3_paths.report(
            ['packages/mediapipe-core/pubspec.yaml'], ['README.md'],
            'COPYBARA_INTEGRATE_REVIEW=x from a:b c')
        self.assertIn('Do not merge it on GitHub', text)
        self.assertIn('COPYBARA_INTEGRATE_REVIEW=x from a:b c', text)
        self.assertIn('1 google3-owned file.', text)

    def test_report_without_label_omits_it(self):
        text = google3_paths.report(
            ['packages/mediapipe-core/pubspec.yaml'], ['README.md'])
        self.assertNotIn('COPYBARA_INTEGRATE_REVIEW', text)


if __name__ == '__main__':
    unittest.main()
