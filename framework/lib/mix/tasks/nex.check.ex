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

    Mix.Tasks.Nex.Routes.print(result, opts[:json])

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
end
