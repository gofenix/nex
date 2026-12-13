defmodule Mix.Tasks.Nex.Start do
  @moduledoc "Starts the production server. Bind with `HOST` and `PORT` or override them with `--host` and `--port`."
  use Mix.Task
  @shortdoc "Start Nex production server"
  def run(args), do: Mix.Tasks.Nex.Server.run(args, :prod)
end
