#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD
negative=false
case "${1:-}" in
  --all)
    if [[ $# != 1 ]]; then
      echo 'Use --all without file arguments.' >&2
      exit 1
    fi
    "$root/scripts/prove.sh"
    exec "$root/scripts/prove.sh" --negative
    ;;
  --negative) negative=true; set -- proof/negative/head.exs proof/negative/refresh.exs proof/negative/limit.exs proof/negative/range.exs ;;
  "") set -- proof/*.exs ;;
esac

if ! command -v lean >/dev/null || ! command -v lake >/dev/null; then
  export PATH="$PATH:${XDG_CACHE_HOME:-$HOME/.cache}/nex/lean-4.36.0/bin"
fi
if ! command -v lean >/dev/null || ! command -v lake >/dev/null; then
  echo 'Put Lean 4.36.0 and lake on PATH or install them under the Nex cache.' >&2
  exit 1
fi

lynx=$("$root/scripts/prepare-lynx.sh")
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
  rejected_law() {
    grep -FA5 "proof for law $1() failed" "$log" |
      grep -F 'is not definitionally equal to the right-hand side' >/dev/null
  }
  if [[ $result != 2 ]] || ! rejected_law head_is_action || ! rejected_law dropped_filter ||
     ! grep -Fq 'proof for law concurrent_refresh() failed' "$log" ||
     ! grep -Fq 'proof for law over_admit() failed' "$log" ||
     [[ $(grep -Fc 'Found a schedule where the program returns false:' "$log") != 2 ]] ||
     ! grep -Fq 'Result: 0/4 passed' "$log"; then
    echo 'Expected rejection of the head and pagination laws and both concurrency mutations' >&2
    exit 1
  fi
  echo 'Negative controls passed. All four failures matched the expected diagnostics.'
else
  verify "$@" 2>&1 | tee "$log"
  # ExUnit counts groups. Lynx prints one timing line per checked theorem.
  elixir -e '
  [log | files] = System.argv()
  {laws, groups} =
    Enum.reduce(files, {0, 0}, fn file, {laws, groups} ->
      tree = file |> Path.expand(System.fetch_env!("NEX_PROOF_ROOT")) |> File.read!() |> Code.string_to_quoted!(file: file)
      {_, {n, g}} = Macro.prewalk(tree, {0, 0}, fn
        # base.exs generates one filter law per item in a literal list.
        {:for, _, [{:<-, _, [_, items]}, [do: body]]}, counts when is_list(items) ->
          {{:__block__, [], List.duplicate(body, length(items))}, counts}

        {:law, _, [_, _]} = node, {n, g} -> {node, {n + 1, g}}
        {:laws, _, args} = node, {n, g} when is_list(args) -> {node, {n, g + 1}}
        node, counts -> {node, counts}
      end)
      if n == 0 or g == 0, do: raise("No proof declarations in #{file}")
      {laws + n, groups + g}
    end)

  output = File.read!(log)
  checked = length(Regex.scan(~r/^(├─|└─) .+\/[0-9]+ \([0-9]+ms\)$/m, output))
  results = Regex.scan(~r/^Result: .*$/m, output, capture: :first) |> List.flatten()
  unless checked == laws and results == ["Result: #{groups} passed"] do
    IO.puts(:stderr, "Expected #{laws} laws in #{groups} groups, got #{checked} timings and #{inspect(results)}")
    System.halt(1)
  end
  IO.puts("Verified #{laws} laws.")
' -- "$log" "$@"
fi
