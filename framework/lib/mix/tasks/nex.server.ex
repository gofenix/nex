defmodule Mix.Tasks.Nex.Server do
  @moduledoc false

  def run(args, env) do
    {opts, _, _} = OptionParser.parse(args, switches: [port: :integer, host: :string])
    dev? = env == :dev
    if dev?, do: check_deps()
    Mix.Task.run("compile")
    Application.put_env(:nex_core, :env, env)
    Nex.Env.init()
    app = Mix.Project.config()[:app]
    module = if app, do: Macro.camelize(to_string(app)), else: "MyApp"
    Application.put_env(:nex_core, :app_module, module)
    if app, do: Application.ensure_all_started(app)
    Enum.each([:bandit, :phoenix_html, :phoenix_live_view], &Application.ensure_all_started/1)
    if dev?, do: Application.ensure_all_started(:file_system)
    {:ok, _} = Nex.Supervisor.start_link()
    port = opts[:port] || Nex.Env.get_integer(:PORT, 4000)
    host = opts[:host] || Nex.Env.get(:HOST, if(dev?, do: "localhost", else: "0.0.0.0"))
    title =
      if dev?,
        do: "\n🚀 Nex dev server starting...",
        else: "🚀 Nex server starting in production mode..."
    IO.puts("""
    #{title}

       App module: #{module}
       URL: http://#{host}:#{port}
       Hot reload: #{if dev?, do: "enabled", else: "disabled"}

    Press Ctrl+C to stop.
    """)
    options = [plug: Nex.Router, port: port, thousand_island_options: [read_timeout: 300_000]]
    {:ok, _} = Bandit.start_link(if dev?, do: options, else: [ip: :any] ++ options)
    Process.sleep(:infinity)
  end
  defp check_deps do
    path = Mix.Project.deps_path()
    if not File.exists?(path) or File.ls!(path) == [] do
      IO.puts("\n📦 Installing dependencies...\n\nPlease run: mix deps.get\n")
      System.halt(1)
    end
  end
end
