defmodule Mix.Tasks.Nex.Dev do
  @moduledoc "Starts the development server with live reload. Accepts `--port` and `--host`."
  use Mix.Task
  @shortdoc "Start Nex development server"
  def run(args), do: Mix.Tasks.Nex.Server.run(args, :dev)
end
