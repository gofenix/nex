defmodule Nex.Flash do
  @moduledoc "Session messages that survive redirects and are cleared after the next dynamic HTML page GET."

  @flash_key :__nex_flash__
  @doc "Stores a flash message by type. Use pop_all/0 to consume messages explicitly."
  def put(type, message) when is_atom(type) do
    Nex.Session.update(@flash_key, %{}, &Map.put(&1, type, message))
    :ok
  end

  @doc "Gets a single flash message by type without clearing it."
  def get(type) when is_atom(type), do: Map.get(peek_all(), type)
  @doc "Returns all flash messages as a map and clears them from the session."
  def pop_all do
    Nex.Session.pop(@flash_key, %{})
  end

  @doc "Returns all flash messages without clearing them."
  def peek_all, do: Nex.Session.get(@flash_key, %{})
  @doc "Clears all flash messages."
  def clear, do: Nex.Session.delete(@flash_key)
end
