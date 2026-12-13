defmodule Nex.SessionCleaner do
  @moduledoc "Background worker that periodically cleans up expired session entries from state storage. Runs every 10 minutes. Completely transparent to users."

  use GenServer
  require Logger

  @cleanup_interval :timer.minutes(10)
  @table :nex_session_store
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  @impl true
  def init(_opts) do
    if Nex.StateTable.cleanup?(), do: schedule_cleanup()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:cleanup, state) do
    cleanup_expired()
    schedule_cleanup()
    {:noreply, state}
  end

  def handle_info(_msg, state), do: {:noreply, state}
  defp schedule_cleanup, do: Process.send_after(self(), :cleanup, @cleanup_interval)

  defp cleanup_expired do
    if Nex.Config.state_node() == :mnesia or :ets.whereis(@table) != :undefined do
      count = Nex.StateTable.cleanup_expired(@table)
      if count > 0, do: Logger.debug("[Nex.Session] Cleaned up #{count} expired session entries")
    end
  end
end
