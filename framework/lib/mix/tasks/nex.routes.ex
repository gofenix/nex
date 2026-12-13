defmodule Mix.Tasks.Nex.Routes do
  @shortdoc "Lists Nex pages, actions and API methods"
  @moduledoc """
  Reads the compiled manifest in production when available. Otherwise lists
  declarations from the source tree. Use `mix nex.check` to validate the source.

      mix nex.routes [--json]
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, []} = OptionParser.parse!(args, strict: [json: :boolean])

    app =
      Application.get_env(:nex_core, :app_module) ||
        Macro.camelize(to_string(Mix.Project.config()[:app]))

    app = Nex.Utils.normalize_module_name(app)
    if Mix.env() == :prod, do: Code.prepend_path(Mix.Project.compile_path())

    routes =
      for type <- [:pages, :api], into: %{} do
        manifest = if Mix.env() == :prod, do: Nex.RouteManifest.routes(app, type)
        inventory = manifest || Nex.Check.inventory(Nex.Config.src_path(), app, type)
        {type, Enum.map(inventory, & &1.entry)}
      end

    print(%{ok: true, issues: [], routes: routes}, opts[:json])
  end

  @doc false
  def print(result, true), do: Mix.shell().info(Jason.encode!(result, pretty: true))

  def print(result, _) do
    for route <- result.routes.pages do
      actions =
        if route.actions == [], do: "", else: " (actions: #{Enum.join(route.actions, ", ")})"

      Mix.shell().info("PAGE #{route.path}  #{route.module}#{actions}")
    end

    for route <- result.routes.api do
      Mix.shell().info("API  #{route.path}  #{route.module}  #{Enum.join(route.methods, ", ")}")
    end

    for issue <- result.issues do
      location = if issue.line, do: "#{issue.file}:#{issue.line}", else: issue.file
      Mix.shell().info("#{location} [#{issue.severity}] [#{issue.code}] #{issue.message}")
    end
  end
end
