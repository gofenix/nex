defmodule Nex.Flash do
  @moduledoc "Session messages that survive redirects and are cleared after the next dynamic HTML page GET."

  alias Nex.Session

  @messages :__nex_flash__
  @versions :__nex_flash_versions__
  @snapshot :nex_flash_snapshot

  @doc "Stores a flash message by type. Use pop_all/0 to consume messages explicitly."
  def put(type, message) when is_atom(type) do
    version = make_ref()

    Session.change_data(:create, :ok, fn data ->
      messages = Map.put(Map.get(data, @messages, %{}), type, message)
      versions = Map.put(Map.get(data, @versions, %{}), type, version)
      {:write, Map.merge(data, %{@messages => messages, @versions => versions}), :ok}
    end)

    # Reads in the current GET see its own writes, but cleanup only owns the
    # versions present at the start of the request.
    case Process.get(@snapshot) do
      {messages, versions} -> Process.put(@snapshot, {Map.put(messages, type, message), versions})
      nil -> :ok
    end

    :ok
  end

  @doc "Gets a single flash message by type without clearing it."
  def get(type) when is_atom(type), do: Map.get(peek_all(), type)

  @doc "Atomically returns and clears the live messages, even during a snapshot read."
  def pop_all do
    result = remove(:all)
    if Process.get(@snapshot), do: Process.put(@snapshot, {%{}, %{}})
    result
  end

  @doc "Returns all flash messages without clearing them."
  def peek_all do
    case Process.get(@snapshot) do
      {messages, _} -> messages
      nil -> Session.get(@messages, %{})
    end
  end

  @doc "Clears all flash messages."
  def clear do
    pop_all()
    :ok
  end

  @doc false
  def snapshot(conn) do
    if conn.method == "GET" do
      data = Session.snapshot([@messages, @versions])
      messages = Map.get(data, @messages, %{})
      versions = Map.get(data, @versions, %{})
      # A pre-upgrade message has no version and may only match another unversioned entry.
      expected = Map.new(messages, fn {key, _} -> {key, versions[key]} end)
      Process.put(@snapshot, {messages, expected})
    else
      Process.delete(@snapshot)
    end

    conn
  end

  @doc false
  def consume_snapshot do
    case Process.get(@snapshot) do
      {_, expected} when map_size(expected) > 0 -> remove(expected)
      _ -> :ok
    end
  end

  defp remove(expected) do
    Session.change_data(:existing, %{}, fn data ->
      messages = Map.get(data, @messages, %{})
      versions = Map.get(data, @versions, %{})

      keys =
        for key <- Map.keys(messages),
            expected == :all or Map.fetch(expected, key) == {:ok, versions[key]},
            do: key

      cond do
        keys == [] ->
          {:keep, %{}}

        length(keys) == map_size(messages) ->
          {:write, Map.drop(data, [@messages, @versions]), messages}

        true ->
          updated = %{data | @messages => Map.drop(messages, keys)}

          {:write, Map.put(updated, @versions, Map.drop(versions, keys)),
           Map.take(messages, keys)}
      end
    end)
  end
end
