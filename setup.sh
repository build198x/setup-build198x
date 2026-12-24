#!/usr/bin/env bash
# Installs Build198x on a GitHub Actions runner. action.yml calls this twice:
# `plan` decides what to install and where, so the cache step between the
# two calls has a key; `install` downloads or builds it and puts it on PATH.
#
# Inputs arrive as INPUT_VERSION, INPUT_SHA256, INPUT_REVISION and GH_TOKEN.
set -euo pipefail

REPO=build198x/build198x
TOOL=build198x
# The last release with an Intel Mac archive.
LAST_INTEL_MAC=0.10.1

fail() {
  echo "::error title=setup-build198x::$*" >&2
  exit 1
}

# The release archive's target triple for this runner.
target() {
  case "${RUNNER_OS}/${RUNNER_ARCH}" in
    Linux/X64) echo x86_64-unknown-linux-gnu ;;
    Linux/ARM64) echo aarch64-unknown-linux-gnu ;;
    macOS/ARM64) echo aarch64-apple-darwin ;;
    macOS/X64) echo x86_64-apple-darwin ;;
    Windows/X64) echo x86_64-pc-windows-msvc ;;
    *) fail "no Build198x release is built for ${RUNNER_OS} ${RUNNER_ARCH}; set \`revision\` to build from source" ;;
  esac
}

# Read from standard input: given a Windows path, sha256sum escapes its
# backslashes and marks the line by putting one in front of the digest.
sha256_of() {
  if command -v sha256sum > /dev/null; then
    sha256sum < "$1" | cut -d' ' -f1
  else
    shasum -a 256 < "$1" | cut -d' ' -f1
  fi
}

fetch() {
  curl --fail --silent --show-error --location \
    --retry 3 --retry-delay 2 --max-time 120 "$1" -o "$2"
}

# `latest`, `0.5.1`, `v0.5.1` and `build198x-v0.5.1` all name a release.
release_tag() {
  local version=$1
  if [ "$version" = latest ]; then
    version="$(gh api "repos/$REPO/releases?per_page=30" \
      --jq "[.[] | select(.draft or .prerelease | not) | .tag_name | select(startswith(\"$TOOL-v\"))][0] // empty")"
    [ -n "$version" ] || fail "could not find the latest $TOOL release in $REPO"
    echo "$version"
    return
  fi
  version=${version#"$TOOL-"}
  echo "$TOOL-v${version#v}"
}

plan() {
  local version=${INPUT_VERSION:-latest} revision=${INPUT_REVISION:-}
  if [ -n "$revision" ] && [ "$version" != latest ]; then
    fail "set \`version\` or \`revision\`, not both"
  fi
  if [ -n "$revision" ]; then
    [[ "$revision" =~ ^[0-9a-f]{40}$ ]] \
      || fail "\`revision\` must be a full 40-character commit SHA, so the build cannot drift"
    {
      echo "mode=source"
      echo "ref=$revision"
      echo "dir=$RUNNER_TEMP/$TOOL-$revision"
      echo "key=$TOOL-source-$RUNNER_OS-$RUNNER_ARCH-$revision"
    } >> "$GITHUB_OUTPUT"
    return
  fi
  local tag
  tag="$(release_tag "$version")"
  {
    echo "mode=release"
    echo "ref=$tag"
    echo "dir=$RUNNER_TEMP/$tag"
    echo "key="
  } >> "$GITHUB_OUTPUT"
}

install_release() {
  local tag=$1 dir=$2 triple archive base expected actual
  triple="$(target)"
  archive="$TOOL-$triple.tar.xz"
  [ "$RUNNER_OS" = Windows ] && archive="$TOOL-$triple.zip"
  base="https://github.com/$REPO/releases/download/$tag"
  mkdir -p "$dir/download" "$dir/bin"
  if ! fetch "$base/$archive" "$dir/download/$archive"; then
    [ "$triple" = x86_64-apple-darwin ] \
      && fail "could not download $archive from release $tag. The last release for Intel Macs is $LAST_INTEL_MAC: set \`version\` to that or an older one, or use an Apple silicon runner"
    fail "could not download $archive from release $tag"
  fi

  # The caller's digest pins the exact bytes. Without one, the archive must
  # at least match the digest the release itself publishes.
  expected=${INPUT_SHA256:-}
  if [ -z "$expected" ]; then
    fetch "$base/$archive.sha256" "$dir/download/$archive.sha256" \
      || fail "release $tag publishes no checksum for $archive; pass \`sha256\`"
    expected="$(cut -d' ' -f1 "$dir/download/$archive.sha256")"
  fi
  expected="$(echo "$expected" | tr 'A-F' 'a-f')"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || fail "\`$expected\` is not a SHA-256 digest"
  actual="$(sha256_of "$dir/download/$archive")"
  [ "$actual" = "$expected" ] \
    || fail "$archive from $tag has SHA-256 $actual, not the expected $expected"

  case "$archive" in
    # Windows' own tar reads ZIP archives; its runners no longer have unzip,
    # and the tar Git Bash finds first cannot.
    *.zip) "${SYSTEMROOT:?}/System32/tar.exe" -xf "$dir/download/$archive" -C "$dir/download" ;;
    *) tar -xJf "$dir/download/$archive" -C "$dir/download" ;;
  esac
  local binary
  binary="$(find "$dir/download" -type f \( -name "$TOOL" -o -name "$TOOL.exe" \) | head -n 1)"
  [ -n "$binary" ] || fail "$archive does not contain $TOOL"
  cp "$binary" "$dir/bin/"
  chmod +x "$dir/bin/"*
  rm -rf "$dir/download"
  echo "sha256=$actual" >> "$GITHUB_OUTPUT"
}

install_source() {
  local revision=$1 dir=$2
  if [ -x "$dir/bin/$TOOL" ] || [ -x "$dir/bin/$TOOL.exe" ]; then
    echo "Using the cached build of $revision."
    return
  fi
  command -v cargo > /dev/null || fail "building from \`revision\` needs Rust on the runner"
  cargo install --git "https://github.com/$REPO" --rev "$revision" \
    --locked --root "$dir" "$TOOL"
}

install() {
  local mode=$PLAN_MODE ref=$PLAN_REF dir=$PLAN_DIR
  if [ "$mode" = source ]; then
    install_source "$ref" "$dir"
  else
    install_release "$ref" "$dir"
  fi
  echo "$dir/bin" >> "$GITHUB_PATH"
  local reported
  reported="$("$dir/bin/$TOOL" --version 2>&1)"
  echo "Installed $reported ($ref)."
  {
    echo "version=$ref"
    echo "path=$dir/bin"
  } >> "$GITHUB_OUTPUT"
}

case "${1:-}" in
  plan) plan ;;
  install) install ;;
  *) fail "usage: setup.sh plan|install" ;;
esac
