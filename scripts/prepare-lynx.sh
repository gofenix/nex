#!/usr/bin/env bash
# Print the verified, patched build directory. Never build in LYNX_DIR.
set -euo pipefail
cd "$(dirname "$0")/.."

revision=0713aa301adb349e2d918c4e46120cb207f19f97
cache=${XDG_CACHE_HOME:-$HOME/.cache}/nex
mkdir -p "$cache"
cache=$(cd "$cache" && pwd -P)
work=$(mktemp -d "$cache/.lynx.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp proof/lynx/ets.patch "$work/ets.patch"
source_dir=${LYNX_DIR:-$cache/lynx-$revision}
build=$cache/lynx-$revision-$(git hash-object "$work/ets.patch")

# Rename atomically on the same filesystem. If another invocation won,
# discard our temporary copy and validate the winner below.
publish() {
  elixir -e '
    [src, dest] = System.argv()
    case File.rename(src, dest) do
      :ok -> :ok
      {:error, reason} when reason in [:eexist, :enotempty] -> :ok
      {:error, reason} -> raise File.Error, reason: reason, path: dest, action: "publish"
    end
  ' -- "$1" "$2"
}

if [[ ! -e "$source_dir" && -z "${LYNX_DIR:-}" ]]; then
  git clone --no-checkout https://github.com/josevalim/lynx.git "$work/upstream" >&2
  git -C "$work/upstream" checkout --detach "$revision" >&2
  publish "$work/upstream" "$source_dir"
fi

# Read tracked contents against a fresh index so local assume-unchanged
# flags cannot hide edits. The supplied checkout is only read.
GIT_INDEX_FILE=$work/source-index git -C "$source_dir" read-tree "$revision"
if [[ "$(git -C "$source_dir" rev-parse HEAD)" != "$revision" ]] ||
   ! GIT_INDEX_FILE=$work/source-index git -C "$source_dir" diff --quiet ||
   ! git -C "$source_dir" diff --cached --quiet HEAD; then
  echo "Expected a clean Lynx checkout at $revision" >&2
  exit 1
fi

if [[ ! -e "$build" ]]; then
  git clone --quiet --no-hardlinks --no-checkout "$source_dir" "$work/build" >&2
  git -C "$work/build" checkout --quiet --detach "$revision" >&2
  git -C "$work/build" apply --index --unidiff-zero "$work/ets.patch"
  publish "$work/build" "$build"
fi

# Reconstruct the expected Git tree independently of the cached index.
# Check both staged and unstaged edits, plus unexpected source files.
expected=$(
  export GIT_INDEX_FILE=$work/index
  git -C "$build" read-tree "$revision" &&
    git -C "$build" apply --cached --unidiff-zero "$work/ets.patch" &&
    git -C "$build" write-tree
)
if [[ "$(git -C "$build" rev-parse HEAD)" != "$revision" ]] ||
   ! git -C "$build" diff --cached --quiet "$expected" ||
   ! GIT_INDEX_FILE=$work/index git -C "$build" diff --quiet ||
   [[ -n "$(git -C "$build" ls-files --others --exclude-standard)" ]]; then
  echo "Unexpected changes in the patched Lynx checkout: $build" >&2
  exit 1
fi
printf '%s\n' "$build"
