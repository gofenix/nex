defmodule Mix.Tasks.Nex.Check do
  @shortdoc "Checks Nex routes and request contracts"

  @moduledoc """
  Checks routes, handler contracts, and static HTMX targets.

      mix nex.check [--json]
  """

  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [json: :boolean])
    compile(opts[:json])

    app =
      Application.get_env(:nex_core, :app_module) ||
        Macro.camelize(to_string(Mix.Project.config()[:app]))

    result = Nex.Check.run(app_module: app)

    if opts[:json], do: Mix.shell().info(Jason.encode!(result, pretty: true)), else: print(result)

    unless result.ok do
      errors = Enum.count(result.issues, &(&1.severity == :error))
      Mix.raise("nex.check found #{errors} error(s)")
    end
  end

  defp compile(true) do
    shell = Mix.shell()
    Mix.shell(Mix.Shell.Quiet)

    try do
      Mix.Task.run("compile")
    after
      Mix.shell(shell)
    end
  end

  defp compile(_), do: Mix.Task.run("compile")

  defp print(result) do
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
      Mix.shell().info("#{location} [#{issue.code}] #{issue.message}")
    end
  end
end
