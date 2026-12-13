defmodule Mix.Tasks.Nex.Build do
  use Mix.Task

  @shortdoc "Compiles and checks a Nex app and builds its route manifest"
  @moduledoc """
  Compiles the application and validates routes and request contracts before
  writing a route manifest to the application's ebin directory.

      mix nex.build

  Defaults to production. Set MIX_ENV explicitly to build another environment.

  Run before packaging a release to make routes available without source files.
  """

  @impl Mix.Task
  def run([]) do
    if Mix.env() == :dev and is_nil(System.get_env("MIX_ENV")) do
      # Re-evaluate the project and its dependencies in the production environment.
      unless Mix.shell().cmd("mix nex.build", env: [{"MIX_ENV", "prod"}]) == 0,
        do: Mix.raise("Production build failed")
    else
      build()
    end
  end

  def run(_args), do: Mix.raise("Usage: mix nex.build")

  defp build do
    app =
      Application.get_env(:nex_core, :app_module) ||
        Macro.camelize(to_string(Mix.Project.config()[:app]))

    manifest = Nex.RouteManifest.module_name(app)
    path = Path.join(Mix.Project.compile_path(), "#{manifest}.beam")
    if File.exists?(path), do: File.rm!(path)
    :code.purge(manifest)
    :code.delete(manifest)

    Mix.Task.run("compile")
    result = Nex.Check.run(app_module: app)

    for issue <- result.issues do
      Mix.shell().info("#{issue.file} [#{issue.code}] #{issue.message}")
    end

    unless result.ok, do: Mix.raise("nex.build failed route validation")

    pages = discover(app, :pages, "Pages")
    api = discover(app, :api, "Api")

    body =
      quote do
        @moduledoc false
        def routes(:pages), do: unquote(Macro.escape(pages))
        def routes(:api), do: unquote(Macro.escape(api))
      end

    {:module, ^manifest, binary, _} = Module.create(manifest, body, file: "nex.build", line: 1)
    File.write!(path, binary)
    Mix.Task.rerun("compile.app", ["--force"])

    Mix.shell().info(
      "Built Nex route manifest (#{length(pages)} pages, #{length(api)} API routes)"
    )
  end

  defp discover(app, type, prefix) do
    src = Nex.Config.src_path()
    app = Nex.Utils.normalize_module_name(app)

    Nex.RouteDiscovery.discover_routes(src, type)
    |> Enum.map(fn route ->
      module = Module.concat([app, prefix | route.module_parts])

      unless Code.ensure_loaded?(module),
        do: Mix.raise("Missing compiled route #{inspect(module)}")

      route
      |> Map.put(:module, module)
      |> Map.update!(:file_path, &Path.relative_to(&1, src))
    end)
  end
end
