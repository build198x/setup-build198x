# setup-build198x

The GitHub Action that installs Build198x on a runner. See
[`../AGENTS.md`](../AGENTS.md) for the Build198x org container and
the 198x family's shared project context (private; not part of this repository) for family-wide context and cross-project
rules. User-facing overview is in [`README.md`](README.md).

## What this is

A composite action: `action.yml` calls `setup.sh` twice, `plan` then
`install`, with a cache step between them for source builds. Nothing here
converts or masters anything; the tool is `build198x/build198x`.

`setup.sh` is the same script as `asm198x/setup-asm198x` with the tool's
name changed. A fix to one usually belongs in both.

## Working here

- The action is its own test. `ci.yml` installs with `uses: ./` on every
  runner type and masters a tape from `tests/code.bin`, whose digest is
  known. A change to `setup.sh` is not checked until that has run.
- Every check that can refuse something has a control proving it refuses: a
  wrong digest must fail the install, a missing input must fail the tool.
- Run `shellcheck setup.sh` and `actionlint` before pushing.
- Inputs only gain defaults that keep existing callers unchanged. Changing
  what an input means, or removing one, is a new major version.
- `main` is protected: changes arrive by pull request and merge by rebase.
  Pull requests run the Linux jobs; a push to `main` runs every runner type,
  and a release waits for that run to pass.
- Callers pin `@v1`, a moving tag. Merging to `main` releases: once CI
  passes there, `release.yml` tags the next `vX.Y.Z` and moves `v1` to it.
  `feat` is a minor version; `fix`, `perf`, `revert` and `refactor` a patch;
  other types release nothing. Never move a `vX.Y.Z` tag.
- When Build198x changes its release archive names or its checksum files,
  this action changes with it. The fixture's digest changes when the tape
  format's output does; update it with the pinned version.
