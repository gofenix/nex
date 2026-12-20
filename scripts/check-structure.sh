#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "Structure check failed: $1" >&2
  exit 1
}

for script in "$ROOT_DIR"/showcase/bestof_ex/priv/repo/*.sh; do
  if grep -qiE '(^|[^[:alnum:]_])PGPASSWORD[[:space:]]*=|postgres(ql)?://[^/@[:space:]]*:[^/@[:space:]]+@' "$script"; then
    fail "embedded database credentials in ${script##*/}"
  fi
done

for path in ".sisyphus" "e2e" "examples/agent_demo"; do
  if [ -e "$ROOT_DIR/$path" ]; then
    fail "forbidden path exists: $path"
  fi
done

if grep -q . < <(find "$ROOT_DIR/nex_base" -maxdepth 1 -type d -name 'nex_base-*'); then
  fail "archived nex_base package snapshot still exists"
fi

if grep -q . < <(find "$ROOT_DIR/examples" \
  \( -path '*/deps/*' -o -path '*/_build/*' -o -path '*/tmp/*' \) -prune -o \
  -type f \( -name 'AGENTS.md' -o -name 'WORKFLOW.md' -o -name '.cursorrules' \) -print); then
  fail "examples/ still contains internal-only agent or editor metadata"
fi

ROOT_DIR="$ROOT_DIR" elixir -e 'Code.eval_string(IO.read(:stdio, :eof))' <<'EOF'
root = System.fetch_env!("ROOT_DIR")
catalog = Path.join(root, "examples/catalog.exs") |> Code.eval_file() |> elem(0)

slugs =
  catalog
  |> Enum.map(& &1.slug)
  |> MapSet.new()

Enum.each(catalog, fn entry ->
  example_path = Path.join([root, "examples", entry.slug])

  unless File.regular?(Path.join(example_path, "mix.exs")) do
    IO.puts(:stderr, "Structure check failed: missing Mix project for #{entry.slug}")
    System.halt(1)
  end
end)

{paths, 0} =
  System.cmd("git", ~w(ls-files -z --cached --others --exclude-standard -- README.md website .github/workflows scripts),
    cd: root
  )

files_to_scan =
  paths
  |> String.split(<<0>>, trim: true)
  # Website tests intentionally request invalid demo slugs to exercise 404 handling.
  |> Enum.reject(&(&1 == "scripts/check-structure.sh" or String.starts_with?(&1, "website/test/")))
  |> Enum.map(&Path.join(root, &1))
  |> Enum.filter(&File.regular?/1)

allowed_non_examples = MapSet.new(["catalog", "test_support", "shared", "README"])
pattern = ~r/\bexamples\/([a-zA-Z0-9_]+)/

Enum.each(files_to_scan, fn file ->
  Regex.scan(pattern, File.read!(file), capture: :all_but_first)
  |> List.flatten()
  |> Enum.each(fn slug ->
    unless MapSet.member?(slugs, slug) or MapSet.member?(allowed_non_examples, slug) do
      IO.puts(:stderr, "Structure check failed: #{file} references unknown example #{slug}")
      System.halt(1)
    end
  end)
end)

# Check inline and reference Markdown links against the checkout. Published guides use
# root-relative website URLs, while other Markdown files use repository paths.
{docs, 0} = System.cmd("git", ~w(ls-files -z --cached --others --exclude-standard -- *.md), cd: root)

exists? = fn
  "website/priv/" <> _, "/docs/" <> slug ->
    Regex.match?(~r/^[a-z0-9_]+$/, slug) and
      File.regular?(Path.join(root, "website/priv/docs/#{slug}.md"))

  "website/priv/" <> _, "/examples/" <> slug ->
    MapSet.member?(slugs, slug)

  "website/priv/" <> _, "/" <> page ->
    case page do
      "" -> File.regular?(Path.join(root, "website/src/pages/index.ex"))
      "docs" -> File.regular?(Path.join(root, "website/priv/docs/intro.md"))
      "static/" <> _ -> File.regular?(Path.join(root, "website/priv/#{page}"))
      _ -> File.regular?(Path.join(root, "website/src/pages/#{page}.ex"))
    end

  source, target ->
    base = if String.starts_with?(target, "/"), do: root, else: Path.dirname(Path.join(root, source))
    path = Path.expand(String.trim_leading(target, "/"), base)
    (path == root or String.starts_with?(path, root <> "/")) and File.exists?(path)
end

broken =
  for source <- String.split(docs, <<0>>, trim: true),
      file = Path.join(root, source),
      File.regular?(file),
      prose = String.replace(File.read!(file), ~r/^(?:```|~~~).*?^(?:```|~~~)[ \t]*$/ms, ""),
      prose = String.replace(prose, ~r/`[^`\n]+`/, ""),
      [_, target] <- Regex.scan(~r/(?:\]\(|^\s*\[[^\]]+\]:)\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?(?:\)|$)/m, prose),
      path = String.trim_leading(target, "<") |> String.trim_trailing(">") |> URI.parse(),
      is_nil(path.scheme) and is_nil(path.host) and path.path not in [nil, ""],
      not exists?.(source, URI.decode(path.path)) do
    "#{source} links to missing target #{target}"
  end

if broken != [] do
  IO.puts(:stderr, Enum.join(Enum.uniq(broken), "\n"))
  System.halt(1)
end
EOF

echo "Structure check passed."
