defmodule Nex.New.Options do
  @moduledoc false

  alias Nex.New.Legacy

  def parse!(args) do
    {opts, parsed_args, invalid} =
      OptionParser.parse(args, strict: [path: :string, starter: :string, local: :string])

    unless invalid == [] do
      invalid_opts = Enum.map_join(invalid, ", ", fn {flag, _} -> flag end)
      Mix.raise("Unknown option(s): #{invalid_opts}. Valid options: --path, --starter, --local")
    end

    if length(parsed_args) > 1, do: Mix.raise("Expected exactly one project name")

    name =
      List.first(parsed_args) ||
        Mix.raise(
          "Expected project name. Usage: mix nex.new my_app [--path PATH] [--starter STARTER] [--local PATH]"
        )

    unless Legacy.valid_name?(name) do
      Mix.raise(
        "Project name must start with a letter and contain only lowercase letters, numbers, and underscores. Reserved names (elixir, mix, nex, etc.) are not allowed."
      )
    end

    starter = Legacy.normalize_starter(opts[:starter])
    base_path = opts[:path] || "."
    project_path = Path.expand(Path.join(base_path, name))

    if File.exists?(project_path), do: Mix.raise("Path #{project_path} already exists")

    %{
      name: name,
      starter: starter,
      base_path: base_path,
      project_path: project_path,
      assigns: %{
        app_name: name,
        module_name: Macro.camelize(name),
        local: source!(opts[:local], starter)
      }
    }
  end

  defp source!(nil, starter) do
    cond do
      Mix.Project.config()[:app] == :nex_new and File.regular?("../framework/lib/nex/page.ex") ->
        source!("..", starter)

      Legacy.nex_core_version() == "0.5.1" ->
        Mix.raise(
          "Hex nex_core 0.5.1 lacks LiveView support. Pass --local PATH to a Nex checkout."
        )

      true ->
        nil
    end
  end

  defp source!(root, starter) do
    files = ~w(framework/mix.exs framework/lib/nex/page.ex)
    files = if starter == :saas, do: ["nex_base/mix.exs" | files], else: files

    for file <- files, not File.regular?(Path.join(root, file)) do
      Mix.raise("Invalid --local checkout. Missing #{Path.join(root, file)}")
    end

    File.cd!(root, &File.cwd!/0)
  end

  def starter_label(starter), do: Legacy.starter_label(starter)
  def skip_deps_install?, do: Legacy.skip_deps_install?()
end
