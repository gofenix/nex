defmodule Nex.Reloader do
  @moduledoc "Hot code reloading for Nex development."

  use GenServer
  require Logger

  @removals [:deleted, :removed, :moved_from, :renamed]
  @changes [:modified, :created, :moved_to] ++ @removals

  @doc false
  def watch_dirs do
    [Nex.Config.src_path(), "lib"]
    |> Enum.map(&Path.expand/1)
    |> Enum.uniq()
    |> Enum.filter(&File.dir?/1)
  end

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  @doc "Check if hot reload is enabled (only in dev environment)"
  defdelegate enabled?(), to: Nex.Config, as: :dev?

  @doc "Returns true when a development file watcher is running."
  def active? do
    enabled?() and GenServer.call(__MODULE__, :active?)
  catch
    :exit, _ -> false
  end

  @doc "Get the timestamp of the last successful reload"
  def last_reload_time do
    GenServer.call(__MODULE__, :last_reload_time)
  catch
    :exit, _ -> 0
  end

  @impl true
  def init(opts) do
    watcher =
      if enabled?() do
        init_watcher(watch_dirs(), Keyword.get(opts, :start_watcher, &FileSystem.start_link/1))
      else
        Logger.debug("[Nex.Reloader] Hot reload disabled (not in dev environment)")
        nil
      end

    {:ok, %{watcher: watcher, last_reload: 0}}
  end

  defp init_watcher([], _start_watcher) do
    Logger.warning("[Nex.Reloader] No watch directories found, hot reload disabled")
    nil
  end

  defp init_watcher(dirs, start_watcher) do
    with :ok <- Application.ensure_loaded(:file_system),
         {:ok, watcher} <- start_watcher.(dirs: dirs) do
      FileSystem.subscribe(watcher)
      Logger.info("[Nex.Reloader] Watching for file changes in #{inspect(dirs)}")
      watcher
    else
      reason ->
        hint =
          if :os.type() == {:unix, :linux},
            do:
              " Install inotify-tools and restart the development server to enable live reload.",
            else: ""

        Logger.warning(
          "[Nex.Reloader] File watcher unavailable (#{inspect(reason)}), hot reload disabled.#{hint}"
        )

        nil
    end
  end

  @impl true
  def handle_call(:active?, _from, state) do
    {:reply, is_pid(state.watcher) and Process.alive?(state.watcher), state}
  end

  def handle_call(:last_reload_time, _from, state), do: {:reply, state.last_reload, state}
  @impl true
  def handle_info({:file_event, _watcher, {path, events}}, state) do
    cond do
      not String.ends_with?(path, ".ex") or not Enum.any?(events, &(&1 in @changes)) ->
        {:noreply, state}

      File.regular?(path) ->
        {:noreply, reload_file(path, state)}

      Enum.any?(events, &(&1 in @removals)) ->
        unload_source(Path.expand(path))
        {:noreply, notify_reload(path, state)}

      true ->
        {:noreply, state}
    end
  end

  def handle_info(_msg, state), do: {:noreply, state}

  # Code.ensure_loaded? can bring a deleted layout back from the project's
  # build directory, even if it was never loaded in this VM.
  defp unload_source(path) do
    source = String.to_charlist(path)

    if Process.whereis(Mix.ProjectStack) && Mix.Project.get() do
      for beam <- Path.wildcard(Path.join(Mix.Project.compile_path(), "*.beam")),
          {:ok, {_, [compile_info: info]}} <- [
            :beam_lib.chunks(String.to_charlist(beam), [:compile_info])
          ],
          info[:source] == source do
        case File.rm(beam) do
          :ok -> :ok
          {:error, :enoent} -> :ok
          {:error, reason} -> Logger.warning("Could not remove stale #{beam}: #{inspect(reason)}")
        end
      end
    end

    for {module, _} <- :code.all_loaded(), source_path(module) == source do
      :code.soft_purge(module)
      :code.delete(module)
      :code.soft_purge(module)
    end
  end

  defp source_path(module) do
    :erlang.get_module_info(module, :compile)[:source]
  rescue
    ArgumentError -> nil
  end

  defp reload_file(path, state) do
    Logger.info("[Nex.Reloader] Recompiling: #{Path.basename(path)}")
    Code.compile_file(path)
    notify_reload(path, state)
  rescue
    e ->
      Logger.error("[Nex.Reloader] ✗ Compile error: #{Exception.message(e)}")
      state
  end

  defp notify_reload(path, state) do
    Nex.RouteDiscovery.clear_cache()

    if Process.whereis(Nex.PubSub),
      do: Phoenix.PubSub.broadcast(Nex.PubSub, "live_reload", {:reload, path})

    %{state | last_reload: System.system_time(:millisecond)}
  end
end
