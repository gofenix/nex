defmodule Mix.Tasks.Nex.Routes do
  @shortdoc "Lists the checked Nex page, action and API routes"
  @moduledoc """
  Prints the same route inventory and diagnostics as `mix nex.check`.

      mix nex.routes [--json]
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Mix.Tasks.Nex.Check.run(args)
end
