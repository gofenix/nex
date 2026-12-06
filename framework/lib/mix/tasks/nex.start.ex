defmodule Mix.Tasks.Nex.Start do
  @moduledoc "Starts the production server. Set `PORT` or `HOST` to change the displayed address."
  use Mix.Task
  @shortdoc "Start Nex production server"
  def run(args), do: Mix.Tasks.Nex.Server.run(args, :prod)
end
