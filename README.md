# setup-build198x

A GitHub Action that installs
[Build198x](https://github.com/build198x/build198x), the 198x family's tool
for converting assets and mastering tapes and disks for 1980s home computers,
and puts `build198x` on the PATH.

```yaml
steps:
  - uses: actions/checkout@v7
  - uses: build198x/setup-build198x@v1
    with:
      version: 0.5.1
  - run: >-
      build198x tape --machine sinclair-zx-spectrum
      --code game.bin --load-address 32768 -o game.tap
```

It downloads the release built for the runner, checks it against a SHA-256
digest, and adds it to the PATH.

It runs on GitHub's Linux (x86-64 and ARM64), macOS (Apple silicon) and
Windows (x86-64) runners. On an Intel Mac runner, set `version` to `0.10.1` or
older: that was the last release for Intel Macs, and we no longer test them.

## Inputs

| Input | Default | What it does |
|---|---|---|
| `version` | `latest` | The release to install: `latest`, or a version such as `0.5.1`. |
| `sha256` | none | The SHA-256 the release archive for this runner must have. |
| `revision` | none | A full commit SHA of `build198x/build198x` to build from source, in place of a release. |
| `token` | the workflow's token | Reads the release list when `version` is `latest`. |

## Outputs

| Output | What it holds |
|---|---|
| `version` | The release tag or commit that was installed. |
| `path` | The folder holding the binary. |
| `sha256` | The SHA-256 of the release archive. Empty for a source build. |

## Choosing what to pin

**`latest`** suits a project that wants new formats and fixes as they arrive.
A new release can change your output, so it does not suit a build whose bytes
are checked.

**A version** holds the tool still. Without `sha256`, the archive is checked
against the digest the release itself publishes, which catches a damaged
download.

**A version and `sha256`** also hold the exact bytes of the tool you tested
with. Each runner type has its own archive and so its own digest; they are
listed in `sha256.sum` on every
[release](https://github.com/build198x/build198x/releases). The action's
`sha256` output gives the digest it installed, if you want to record it.

**`revision`** builds a commit that has not been released, with
`cargo install`, and caches the result for later runs. It takes a full
40-character SHA, because a branch or short SHA could build something else
tomorrow. GitHub's runners have Rust; a self-hosted runner needs it
installed.

## Licence

GPL-2.0-or-later, the same as Build198x. See [`LICENSE`](LICENSE).
