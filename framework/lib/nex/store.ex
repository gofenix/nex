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
    with {_, data, _} <- current_row(), do: Map.get(data, key, default), else: (nil -> default)
  end

  @doc "Put value into page store"
  def put(key, value) do
    id = get_page_id()
    StateTable.ensure(@table)
    StateTable.put(@table, id, StateTable.lookup(@table, id), key, value, &expiry/0)
  end

  @doc "Atomically updates a value. The callback must be pure because contention can retry it."
  def update(key, default, fun) do
    id = get_page_id()
    StateTable.ensure(@table)
    update_row(id, key, default, fun)
  end

  defp update_row(id, key, default, fun) do
    row = StateTable.lookup(@table, id)
    data = StateTable.data(row)
    value = fun.(Map.get(data, key, default))

    if StateTable.write(@table, row, {id, Map.put(data, key, value), expiry()}),
      do: value,
      else: update_row(id, key, default, fun)
  end

  @doc "Delete value from page store"
  def delete(key) do
    StateTable.delete(@table, current_row(), key, &expiry/0)
    :ok
  end

  @doc "Delete all state for a page"
  def clear_page(page_id) do
    StateTable.ensure(@table)
    :ets.delete(@table, page_id)
    :ok
  end

  @impl true
  def init(_opts) do
    StateTable.ensure(@table)
    schedule_cleanup()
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

  defp current_row do
    StateTable.lookup(@table, get_page_id())
  rescue
    ArgumentError ->
      StateTable.ensure(@table)
      StateTable.lookup(@table, get_page_id())
  end

  defp expiry, do: System.system_time(:millisecond) + @default_ttl
  defp schedule_cleanup, do: Process.send_after(self(), :cleanup, @cleanup_interval)

  defp cleanup_expired do
    count = StateTable.cleanup_expired(@table)
    if count > 0, do: Logger.debug("[Nex.Store] Cleaned up #{count} expired entries")
  end
end
