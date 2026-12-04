## Change

Describe the problem and resulting behavior. Link related issues in this repository.

## Validation

Describe the checks performed, including relevant platforms, models, and native
SDK versions. State any checks that could not run and why.

## Compatibility

Describe any required application changes, package migrations, or runtime updates.

## Where it lands

Files under `packages/` (except the `NOTICE` files) are developed in Google's
repository and exported here by Copybara. A pull request that changes them is
reviewed and tested here, then imported into google3 instead of merged; keep
the CI, gallery, tool and doc changes that go with it in this pull request, so
both halves land in one commit (CONTRIBUTING.md, "Where a change lands").

- [ ] Changes only files outside `packages/` or the `NOTICE` files: merged here.
- [ ] Changes files under `packages/`: imported into google3.
