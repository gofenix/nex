# Run from installer with mix run sync_dashboard.exs [--check].
check? =
  case System.argv() do
    ["--check"] -> true
    [] -> false
    _ -> Mix.raise("Usage: mix run sync_dashboard.exs [--check]")
  end

root = Path.expand("../examples/dashboard", __DIR__)
shared = Path.expand("../examples/shared/static", __DIR__)
assets = Path.expand("lib/nex/new/templates/static", __DIR__)
assigns = %{app_name: "dashboard", module_name: "Dashboard"}

sync = fn file, content ->
  if File.read(file) != {:ok, content} do
    if check?, do: Mix.raise("Out of sync: #{file}")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, content)
  end
end

for asset <- Path.wildcard(Path.join(shared, "**/*")), File.regular?(asset) do
  sync.(Path.join(assets, Path.relative_to(asset, shared)), File.read!(asset))
end

files =
  for {path, contents} <- Nex.New.Template.project_files(assigns, :saas),
      String.starts_with?(path, ["src/", "test/"]) or
        path in ~w(mix.exs db/.gitkeep .gitignore .env.example README.md priv/static/workspace.css) do
    contents =
      case path do
        ".env.example" ->
          String.trim_trailing(contents) <> "\n"

        "mix.exs" ->
          contents
          |> String.replace(
            ~s({:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}),
            ~s({:nex_core, path: "../../framework"}, {:nex_examples_test_support, path: "../test_support", only: :test, runtime: false})
          )
          |> String.replace(
            ~s({:nex_base, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "nex_base"}),
            ~s({:nex_base, path: "../../nex_base"})
          )

        "README.md" ->
          """
          # Dashboard

          Generated from the SaaS starter with local dependencies. Run `mix deps.get`
          and `mix nex.dev`, then open http://localhost:4000. Run `mix test` to test
          the database and account boundaries. Edit the templates in
          `installer/lib/nex/new/templates`, then run `mix run sync_dashboard.exs`
          from `installer`. Add `--check` to detect drift without writing files.

          """ <>
            (contents
             |> String.split("## Accounts and projects")
             |> List.last()
             |> String.split("## Deployment")
             |> hd()
             |> String.trim()) <> "\n"

        _ ->
          contents
      end

    contents =
      if String.ends_with?(path, [".ex", ".exs"]),
        do: IO.iodata_to_binary([Code.format_string!(contents), "\n"]),
        else: contents

    sync.(Path.join(root, path), contents)
    path
  end

for path <- Path.wildcard(Path.join(root, "src/**/*.ex")),
    Path.relative_to(path, root) not in files do
  Mix.raise("Unexpected generated file: #{path}")
end

for path <- ["nex.css", "fonts"] do
  link = Path.join(root, "priv/static/" <> path)
  target = "../../../shared/static/" <> path

  if File.read_link(link) != {:ok, target} do
    if check?, do: Mix.raise("Out of sync: #{link}")
    File.ln_s!(target, link)
  end
end
