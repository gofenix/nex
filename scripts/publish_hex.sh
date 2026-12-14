#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'Release check failed: %s\n' "$*" >&2
    exit 1
}

case "$#:${1:-}" in
    0:) mode=publish ;;
    1:--check) mode=check ;;
    *) fail "Usage: $0 [--check]" ;;
esac

unset CDPATH
cd "$(dirname "${BASH_SOURCE[0]}")/.."
version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid VERSION: $version"
dirs=(framework nex_base installer)
packages=(nex_core nex_base nex_new)

for file in CHANGELOG.md framework/CHANGELOG.md installer/CHANGELOG.md; do
    heading=$(awk '/^## / {print; exit}' "$file")
    date=${heading##* }
    [[ $heading == "## [Nex $version] - $date" && $date =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] ||
        fail "Expected a dated $version entry at the top of $file"
    [[ $date == "${release_date:-$date}" ]] || fail "Inconsistent release date in $file"
    release_date=$date
done

for dir in "${dirs[@]}"; do
    local_version=$(cat "$dir/VERSION")
    [[ $local_version == "$version" ]] || fail "$dir/VERSION must match $version"
done

require_clean_main() {
    local branch changes
    branch=$(git branch --show-current)
    [[ $branch == main ]] || fail "Publish from main"
    changes=$(git status --porcelain)
    [[ -z $changes ]] || fail "Publishing requires a clean working tree"
}

if [[ $mode == publish ]]; then
    require_clean_main
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/nex-hex.XXXXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT

# Build with isolated Hex state. Inspect the shipped files, including hidden templates.
for i in "${!dirs[@]}"; do
    dir=${dirs[i]}
    package=${packages[i]}
    out="$tmp/$package"
    mkdir -p "$out"
    echo "Checking $package $version"
    (
        cd "$dir"
        unset HEX_API_KEY
        export HEX_HOME="$tmp/hex" HEX_OFFLINE=1 MIX_BUILD_PATH="$tmp/build/$package"
        mix hex.build --output "$out/package.tar" > "$out/build.log" || {
            cat "$out/build.log" >&2
            fail "Could not build $package"
        }
        tar -xOf "$out/package.tar" metadata.config > "$out/metadata"
        for key in name app version; do
            expected=$package
            if [[ $key == version ]]; then expected=$version; fi
            grep -Fxq "{<<\"$key\">>,<<\"$expected\">>}." "$out/metadata" ||
                fail "$dir/mix.exs must declare $key $expected"
        done
        tar -xOf "$out/package.tar" contents.tar.gz | tar -xzf - -C "$out"
        diff -r lib "$out/lib" || fail "Incomplete lib directory in $package"
    )
done

# Verify that both templates in the archive resolve to the intended Git sources.
(
    cd "$tmp/nex_new"
    unset HEX_API_KEY
    HEX_HOME="$tmp/hex" HEX_OFFLINE=1 MIX_ENV=prod mix run --no-start -e '
        for starter <- [:basic, :saas] do
          name = Atom.to_string(starter)
          files = Nex.New.Template.project_files(%{app_name: name, module_name: Macro.camelize(name)}, starter)
          File.mkdir!(name)
          File.write!(Path.join(name, "mix.exs"), Map.fetch!(Map.new(files), "mix.exs"))
          Mix.Project.in_project(starter, name, fn _ ->
            deps = Mix.Project.config()[:deps]
            for {dep, path} <- [nex_core: "framework", nex_base: "nex_base"],
                dep == :nex_core or starter == :saas do
              opts = Keyword.fetch!(deps, dep)
              unless opts[:git] == "https://github.com/gofenix/nex.git" and
                       opts[:branch] == "main" and opts[:sparse] == path,
                do: Mix.raise("Unexpected #{dep} source in #{starter}")
            end
          end)
        end
    '
)

# Check all releases before the first upload. Only an explicit 404 means available.
for package in "${packages[@]}"; do
    status=$(curl -q -sS --connect-timeout 10 --max-time 30 -o /dev/null -w '%{http_code}' \
        "https://hex.pm/api/packages/$package/releases/$version")
    case "$status" in
        404) echo "$package $version is available" ;;
        200) fail "$package $version already exists on Hex" ;;
        *) fail "Cannot verify $package $version on Hex (HTTP $status)" ;;
    esac
done

if [[ $mode == check ]]; then
    echo "Package checks passed. Publishing also requires a clean main branch."
    exit 0
fi

require_clean_main
for i in "${!dirs[@]}"; do
    echo "Publishing ${packages[i]} $version"
    (cd "${dirs[i]}" && mix hex.publish --yes)
done
