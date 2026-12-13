defmodule Nex.Store do
  @moduledoc "Page-scoped state management for Nex applications."

  use GenServer
  require Logger

  alias Nex.StateTable

  @table :nex_store
  @page_id_key :nex_page_id
  @default_ttl :timer.hours(1)
  @cleanup_interval :timer.minutes(5)
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  @doc "Generate a new page ID"
  def generate_page_id, do: :crypto.strong_rand_bytes(12) |> Base.url_encode64()
  @doc "Set current page ID in process dictionary (called by Nex.Handler)"
  def set_page_id(page_id), do: Process.put(@page_id_key, page_id)
  @doc false
  def defer_page_id, do: Process.put(@page_id_key, {__MODULE__, :deferred})
  @doc "Get current page ID from process dictionary"
  def get_page_id do
    case Process.get(@page_id_key, "unknown") do
      {__MODULE__, :deferred} ->
        page_id = Nex.Utils.generate_hex(16)
        set_page_id(page_id)
        page_id

      id ->
        id
    end
  end

  @doc "Clear page_id from process dictionary (called by Nex.Handler after request)"
  def clear_process_dictionary, do: Process.delete(@page_id_key)
  @doc "Get value from page store"
  def get(key, default \\ nil) do
    id = get_page_id()

    StateTable.run(@table, fn ->
      Map.get(StateTable.data(StateTable.lookup(@table, id)), key, default)
    end)
  end

  @doc "Put value into page store"
  def put(key, value), do: update(key, nil, fn _ -> value end)

  @doc "Atomically updates a value. The callback must be pure because contention can retry it."
  def update(key, default, fun) do
    StateTable.change(@table, get_page_id(), @default_ttl, fn data ->
      value = fun.(Map.get(data, key, default))
      {:write, Map.put(data, key, value), value}
    end)
  end

  @doc "Delete value from page store"
  def delete(key) do
    StateTable.change(@table, get_page_id(), @default_ttl, fn data ->
      if Map.has_key?(data, key), do: {:write, Map.delete(data, key), :ok}, else: {:keep, :ok}
    end)
  end

  @doc "Delete all state for a page"
  def clear_page(page_id) do
    StateTable.run(@table, fn -> StateTable.delete(@table, page_id) end)
    :ok
  end

  @impl true
  def init(_opts) do
    if StateTable.local?(), do: StateTable.ensure(@table)
    if StateTable.cleanup?(), do: schedule_cleanup()

    {:ok, %{table: @table}}
  end

  @impl true
  def handle_info(:cleanup, state) do
    cleanup_expired()
    schedule_cleanup()
    {:noreply, state}
  end

  @impl true
  def handle_info(_msg, state), do: {:noreply, state}

  defp schedule_cleanup, do: Process.send_after(self(), :cleanup, @cleanup_interval)

  defp cleanup_expired do
    count = StateTable.cleanup_expired(@table)
    if count > 0, do: Logger.debug("[Nex.Store] Cleaned up #{count} expired entries")
  end
end
