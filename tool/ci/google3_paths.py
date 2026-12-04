"""Which files Google's repository owns, and what a pull request changes there.

Since 0.6.0, Google's internal repository (google3) is the source of truth for
the package files, and Copybara exports them to this repository
(CONTRIBUTING.md, "Where a change lands"). Everything else lives only here.
A change to a google3-owned file that is merged on GitHub is overwritten by
the next export, so such a pull request is imported into google3 instead.

`is_google3_owned` mirrors the paths of the Copybara workflow: every file
under `packages/`, except the files it leaves out (`EXCLUDED`). Keep
`EXCLUDED` equal to the `exclude` list of `destination_files` in
copy.bara.sky. A left-out file missing from `EXCLUDED` is reported as
google3-owned, the safe side: it asks for an import that was not needed,
never a merge that the next export would undo.

Run on a pull request (`.github/workflows/google3-paths.yaml`), it lists the
changed files on each side in the job summary and prints the
`COPYBARA_INTEGRATE_REVIEW` line that imports the pull request as one change,
so its GitHub-only files land in the same commit as the export:

    python3 -B tool/ci/google3_paths.py --base <sha> --head <sha> \
        [--pr-url URL --pr-from OWNER:BRANCH --pr-head SHA]

It only reports: it exits 0 whatever the pull request changes.
"""
import argparse
import os
import re
import subprocess
import sys

OWNED_ROOT = 'packages/'

# Files under packages/ that Copybara leaves out, so they live only on GitHub.
# Patterns: `*` matches within one path segment, `**` across segments.
EXCLUDED = (
    # The files 0.6.0 changed under packages/ through the GitHub half (#101),
    # not the export (a47d92de): the NOTICE files and core's third_party
    # notes, kept out of google3 for its licence checks, and the vision
    # package's Gradle file, which only GitHub's tools read.
    'packages/*/NOTICE',
    'packages/mediapipe-core/third_party/NOTICE',
    'packages/mediapipe-core/third_party/README.md',
    'packages/mediapipe-task-vision/android/build.gradle',
)


def _pattern(glob):
    parts = []
    i = 0
    while i < len(glob):
        if glob.startswith('**', i):
            parts.append('.*')
            i += 2
        elif glob[i] == '*':
            parts.append('[^/]*')
            i += 1
        else:
            parts.append(re.escape(glob[i]))
            i += 1
    return re.compile(''.join(parts) + r'\Z')


_EXCLUDED = tuple(_pattern(glob) for glob in EXCLUDED)


def is_google3_owned(path):
    """Whether Copybara exports `path` from google3 (a POSIX repo path)."""
    if not path.startswith(OWNED_ROOT):
        return False
    return not any(pattern.match(path) for pattern in _EXCLUDED)


def split_paths(paths):
    """Splits `paths` into (google3-owned, GitHub-only), each sorted."""
    owned = sorted(p for p in paths if is_google3_owned(p))
    github = sorted(p for p in paths if not is_google3_owned(p))
    return owned, github


def integrate_label(pr_url, pr_from, pr_head):
    """The CL description line that makes Copybara's export include this pull
    request's GitHub-only files and close it as merged (git.integrate's
    default FAKE_MERGE_AND_INCLUDE_FILES)."""
    return f'COPYBARA_INTEGRATE_REVIEW={pr_url} from {pr_from} {pr_head}'


def report(owned, github, label=None):
    """Markdown for the job summary."""
    lines = ['## google3-owned and GitHub-only files', '']
    if not owned:
        lines.append('This pull request changes no google3-owned file: it can '
                     'be merged on GitHub.')
    else:
        lines += [
            f'This pull request changes {len(owned)} google3-owned '
            f'file{"s" if len(owned) != 1 else ""}. Do not merge it on '
            'GitHub, where the next export would overwrite the change: import it '
            'into google3 (CONTRIBUTING.md, "Where a change lands").',
        ]
        if github and label:
            lines += [
                '',
                f'It also changes {len(github)} GitHub-only '
                f'file{"s" if len(github) != 1 else ""}. With this line in '
                'the CL description, the export lands them in the same commit '
                'and closes this pull request as merged:',
                '',
                '```',
                label,
                '```',
            ]
    for title, paths in (('google3-owned', owned), ('GitHub-only', github)):
        if paths:
            lines += ['', f'<details><summary>{title} ({len(paths)})</summary>',
                      '', *[f'- `{p}`' for p in paths], '', '</details>']
    return '\n'.join(lines) + '\n'


def changed_paths(base, head):
    out = subprocess.run(
        ['git', 'diff', '--name-only', '--no-renames', base, head],
        check=True, capture_output=True, text=True).stdout
    return [line for line in out.splitlines() if line]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--base', required=True)
    parser.add_argument('--head', required=True)
    parser.add_argument('--pr-url', default='')
    parser.add_argument('--pr-from', default='')
    parser.add_argument('--pr-head', default='')
    args = parser.parse_args(argv)
    owned, github = split_paths(changed_paths(args.base, args.head))
    label = None
    if args.pr_url and args.pr_from and args.pr_head:
        label = integrate_label(args.pr_url, args.pr_from, args.pr_head)
    text = report(owned, github, label)
    print(text)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write(text)
    if owned:
        print(f'::notice title=google3-owned files::{len(owned)} changed file(s) '
              'are exported from google3; import this pull request there '
              'instead of merging it on GitHub.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
