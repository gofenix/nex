catalog_path = Path.expand("../examples/catalog.exs", __DIR__)
catalog = catalog_path |> Code.eval_file() |> elem(0)

mode =
  System.argv()
  |> List.first()
  |> Kernel.||("all")

filter_entries = fn key ->
  Enum.filter(catalog, &Map.get(&1, key, false))
end

test_paths =
  Enum.map(filter_entries.(:test), &"examples/#{&1.slug}") ++
    ~w(showcase/bestof_ex internal/regression/auth_demo internal/regression/energy_dashboard)

render_matrix = fn paths ->
  paths
  |> Enum.map(fn path ->
    slug = Path.basename(path)
    ~s({"name":"#{slug}","cwd":"#{path}"})
  end)
  |> Enum.join(",")
  |> then(&~s({"include":[#{&1}]}))
end

case mode do
  "all" ->
    Enum.each(catalog, &IO.puts(&1.slug))

  "featured" ->
    Enum.each(filter_entries.(:featured), &IO.puts(&1.slug))

  "test" ->
    Enum.each(filter_entries.(:test), &IO.puts(&1.slug))

  "verify" ->
    Enum.each(filter_entries.(:verify), &IO.puts(&1.slug))

  "test-paths" ->
    Enum.each(test_paths, &IO.puts/1)

  "matrix" ->
    IO.puts("matrix=#{render_matrix.(test_paths)}")

  other ->
    IO.puts(:stderr, "Unknown mode: #{other}")
    System.halt(1)
end
