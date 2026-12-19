#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD
revision=8a6d4abe610d45d74377de4e0768b4ecc6bef30f
lynx=${LYNX_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/nex/lynx-$revision}

negative=false
case "${1:-}" in
  --negative) negative=true; set -- proof/negative/head.exs proof/negative/refresh.exs proof/negative/limit.exs ;;
  "") set -- proof/*.exs ;;
esac

if [[ ! -e "$lynx" && -z "${LYNX_DIR:-}" ]]; then
  git clone https://github.com/gofenix/lynx.git "$lynx"
  git -C "$lynx" checkout --detach "$revision"
fi
if [[ "$(git -C "$lynx" rev-parse HEAD)" != "$revision" ]] || ! git -C "$lynx" diff --quiet HEAD; then
  echo "Expected a clean Lynx checkout at $revision" >&2
  exit 1
fi
lynx=$(cd "$lynx" && pwd)
if ! (cd "$lynx" && lean --version | grep 'version 4\.36\.0,' >/dev/null); then
  echo 'Put Lean 4.36.0 and lake on PATH.' >&2
  exit 1
fi

for project in framework nex_base installer; do
  (cd "$project" && MIX_ENV="test" mix compile)
done

export LYNX_CACHE=0 LYNX_DEBUG=lean NEX_PROOF_ROOT="$root"
cd "$lynx"
verify() {
  MIX_ENV=dev mix run -e '
  root = System.fetch_env!("NEX_PROOF_ROOT")
  (for app <- ~w(framework nex_base installer),
      dir <- Path.wildcard(Path.join(root, "#{app}/_build/test/lib/*/ebin")),
      do: {Path.basename(Path.dirname(dir)), dir})
  |> Enum.uniq_by(&elem(&1, 0))
  |> Enum.each(fn {_, dir} -> true = Code.prepend_path(dir) end)

  ExUnit.start(seed: 0, trace: true)
  Enum.each(System.argv(), &Code.require_file(&1, root))
' -- "$@"
}

log=$(mktemp)
trap 'rm -f "$log"' EXIT
if "$negative"; then
  result=0
  verify "$@" 2>&1 | tee "$log" || result=$?
  if [[ $result != 2 ]] || ! grep -Fq 'proof for law head_is_action() failed' "$log" ||
     ! grep -Fq 'is not definitionally equal to the right-hand side' "$log" ||
     ! grep -Fq 'proof for law concurrent_refresh() failed' "$log" ||
     ! grep -Fq 'proof for law over_admit() failed' "$log" ||
     [[ $(grep -Fc 'Found a schedule where the program returns false:' "$log") != 2 ]] ||
     ! grep -Fq 'Result: 0/3 passed' "$log"; then
    echo 'Expected the false head law and both concurrency mutations to fail' >&2
    exit 1
  fi
  echo 'Negative controls passed. All three failures matched the expected diagnostics.'
else
  verify "$@" 2>&1 | tee "$log"
  # ExUnit counts groups. Lynx prints one timing line per checked theorem.
  laws=$(grep -Ec '^(├─|└─) .+/[0-9]+ \([0-9]+ms\)$' "$log" || true)
  if [[ ${laws:-0} -eq 0 ]] || ! grep -Eq '^Result: [1-9][0-9]* passed$' "$log"; then
    echo 'Expected a nonempty suite of passing Lynx laws' >&2
    exit 1
  fi
  echo "Verified $laws laws."
fi
