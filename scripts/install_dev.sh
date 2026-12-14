#!/usr/bin/env bash
# Generate a project from this checkout without replacing installed Mix archives.
set -euo pipefail

if (( $# == 0 )) || [[ $1 == --help ]]; then
  echo 'This script now creates a local project and leaves your installed archives unchanged.'
  echo 'Usage: bash scripts/install_dev.sh my_app [--path ..] [--starter basic|saas]'
  if (( $# == 0 )); then exit 1; fi
  exit 0
fi

root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nex-new.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
archives=${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives}
export MIX_ARCHIVES="$tmp/archives"
mkdir "$MIX_ARCHIVES"
shopt -s nullglob
hex=("$archives"/hex-*)
if (( ${#hex[@]} == 0 )); then
  echo "Install Hex first with mix local.hex" >&2
  exit 1
fi
cp -R "${hex[@]}" "$MIX_ARCHIVES/"
unset MIX_BUILD_PATH MIX_DEPS_PATH MIX_PATH MIX_EXS
(
  cd "$root/installer"
  export MIX_ENV=prod MIX_BUILD_PATH="$tmp/build"
  mix archive.build -o "$tmp/nex_new.ez"
  mix archive.install --force "$tmp/nex_new.ez"
)
mix nex.new "$@" --local "$root"
