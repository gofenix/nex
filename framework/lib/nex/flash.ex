defmodule Nex.Flash do
  @moduledoc "One-time flash messages for Nex applications."

  @flash_key :__nex_flash__
  @doc "Puts a flash message. Stored in session, survives one redirect."
  def put(type, message) when is_atom(type) do
    Nex.Session.put(@flash_key, Map.put(peek_all(), type, message))
    :ok
  end

  @doc "Gets a single flash message by type without clearing it."
  def get(type) when is_atom(type), do: Map.get(peek_all(), type)
  @doc "Returns all flash messages as a map and clears them from the session."
  def pop_all do
    messages = peek_all()
    clear()
    messages
  end

  @doc "Returns all flash messages without clearing them."
  def peek_all, do: Nex.Session.get(@flash_key, %{})
  @doc "Clears all flash messages."
  def clear, do: Nex.Session.delete(@flash_key)
end
