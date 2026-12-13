defmodule Mix.Tasks.Nex.Server do
  @moduledoc false

  def run(args, env) do
    {opts, _} = OptionParser.parse!(args, strict: [port: :integer, host: :string])
    dev? = env == :dev
    if dev?, do: check_deps()
    Mix.Task.run("compile")
    Application.put_env(:nex_core, :env, env)
    Nex.Env.init()
    options = listener_options(opts, env)
    app = Mix.Project.config()[:app]
    module = if app, do: Macro.camelize(to_string(app)), else: "MyApp"
    Application.put_env(:nex_core, :app_module, module)
    if app, do: ensure_started!(app)
    Enum.each([:bandit, :phoenix_html, :phoenix_live_view], &ensure_started!/1)
    if dev?, do: ensure_started!(:file_system)
    {:ok, _} = Nex.Supervisor.start_link()
    {:ok, listener} = Bandit.start_link(options)
    {:ok, {ip, port}} = ThousandIsland.listener_info(listener)
    host = if tuple_size(ip) == 8, do: "[#{:inet.ntoa(ip)}]", else: :inet.ntoa(ip)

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

    Process.sleep(:infinity)
  end

  @doc false
  def listener_options(opts, env) do
    host = opts[:host] || Nex.Env.get(:HOST, if(env == :dev, do: "localhost", else: "0.0.0.0"))
    port = opts[:port] || Nex.Env.get_integer(:PORT, 4000)

    [
      plug: Nex.Router,
      ip: parse_host(host),
      port: port,
      thousand_island_options: [read_timeout: 300_000]
    ]
  end

  defp parse_host("localhost"), do: {127, 0, 0, 1}

  defp parse_host(host) do
    case :inet.parse_strict_address(String.to_charlist(host)) do
      {:ok, ip} ->
        ip

      {:error, _} ->
        Mix.raise("Invalid host #{inspect(host)}. Expected localhost or an IPv4 or IPv6 address.")
    end
  end

  @doc false
  def ensure_started!(app) do
    case Application.ensure_all_started(app) do
      {:ok, _} ->
        :ok

      {:error, {failed, reason}} ->
        Mix.raise(
          "Could not start #{app}. #{failed} failed with #{Application.format_error(reason)}"
        )
    end
  end

  defp check_deps do
    path = Mix.Project.deps_path()

    if not File.exists?(path) or File.ls!(path) == [] do
      IO.puts("\n📦 Installing dependencies...\n\nPlease run: mix deps.get\n")
      System.halt(1)
    end
  end
end
