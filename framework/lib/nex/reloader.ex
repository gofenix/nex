defmodule Nex.Reloader do
  @moduledoc "Hot code reloading for Nex development."

  use GenServer
  require Logger

  @watch_dirs ["src/", "lib/"]
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  @doc "Check if hot reload is enabled (only in dev environment)"
  defdelegate enabled?(), to: Nex.Config, as: :dev?
  @doc "Get the timestamp of the last successful reload"
  def last_reload_time do
    GenServer.call(__MODULE__, :last_reload_time)
  catch
    :exit, _ -> 0
  end
  @impl true
  def init(_opts) do
    watcher =
      if enabled?() do
        init_watcher(
          Enum.filter(@watch_dirs, &File.dir?/1),
          Application.ensure_loaded(:file_system)
        )
      else
        Logger.debug("[Nex.Reloader] Hot reload disabled (not in dev environment)")
        nil
      end
    {:ok, %{watcher: watcher, last_reload: 0}}
  end
  defp init_watcher([_ | _] = dirs, :ok) do
    {:ok, watcher} = FileSystem.start_link(dirs: dirs)
    FileSystem.subscribe(watcher)
    Logger.info("[Nex.Reloader] Watching for file changes in #{inspect(dirs)}")
    watcher
  end
  defp init_watcher(_dirs, result) do
    reason =
      if result == :ok,
        do: "No watch directories found",
        else: "file_system not available, hot reload disabled"
    Logger.warning("[Nex.Reloader] #{reason}")
    nil
  end
  @impl true
  def handle_call(:last_reload_time, _from, state), do: {:reply, state.last_reload, state}
  @impl true
  def handle_info({:file_event, _watcher, {path, events}}, state) do
    {:noreply, if(should_reload?(path, events), do: reload_file(path, state), else: state)}
  end
  def handle_info(_msg, state), do: {:noreply, state}
  defp should_reload?(path, events) do
    String.ends_with?(path, ".ex") and
      Enum.any?(events, &(&1 in [:modified, :created, :renamed]))
  end
  defp reload_file(path, state) do
    Logger.info("[Nex.Reloader] Recompiling: #{Path.basename(path)}")
    Code.compile_file(path)
    Logger.info("[Nex.Reloader] ✓ Reloaded successfully")
    Nex.RouteDiscovery.clear_cache()
    Phoenix.PubSub.broadcast(Nex.PubSub, "live_reload", {:reload, path})
    %{state | last_reload: System.system_time(:millisecond)}
  rescue
    e ->
      Logger.error("[Nex.Reloader] ✗ Compile error: #{Exception.message(e)}")
      state
  end
end
