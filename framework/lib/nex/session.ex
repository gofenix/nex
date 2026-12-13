defmodule Nex.Session do
  @moduledoc "Session-scoped state management — persists across page navigations for the same browser session."

  alias Nex.{StateTable, Token}

  @cookie_name "_nex_session"
  @session_id_key :nex_session_id
  @dirty_key :nex_session_dirty
  @salt "nex.session"
  @default_ttl_seconds 7 * 24 * 3600
  @table :nex_session_store
  @doc "Gets a value from the current session."
  def get(key, default \\ nil), do: table_get(session_id(), key, default)
  @doc "Puts a value into the current session."
  def put(key, value), do: update(key, nil, fn _ -> value end)

  @doc "Atomically updates a session value. The pure callback may run more than once."
  def update(key, default, fun) do
    change_data(:create, nil, fn data ->
      value = fun.(Map.get(data, key, default))
      {:write, Map.put(data, key, value), value}
    end)
  end

  @doc false
  def snapshot(keys) do
    if id = session_id() do
      StateTable.run(@table, fn ->
        @table |> StateTable.lookup(id) |> StateTable.data() |> Map.take(keys)
      end)
    else
      %{}
    end
  end

  @doc false
  def change_data(mode, default, fun) do
    id = if mode == :create, do: get_or_create_session_id(), else: session_id()

    if id do
      {changed, value} =
        StateTable.change(@table, id, ttl_ms(), fn data ->
          case fun.(data) do
            {:write, updated, value} -> {:write, updated, {true, value}}
            {:keep, value} -> {:keep, {false, value}}
          end
        end)

      if changed, do: mark_dirty()
      value
    else
      default
    end
  end

  @doc "Deletes a key from the current session."
  def delete(key) do
    pop(key, nil)
    :ok
  end

  @doc false
  def pop(key, default) do
    change_data(:existing, default, fn data ->
      case Map.fetch(data, key) do
        {:ok, value} -> {:write, Map.delete(data, key), value}
        :error -> {:keep, default}
      end
    end)
  end

  @doc "Clears all data from the current session and deletes the session cookie."
  def clear do
    session_id = session_id()

    if session_id do
      StateTable.run(@table, fn -> StateTable.delete(@table, session_id) end)
      Nex.Cookie.delete(@cookie_name)
      clear_process_state()
    end

    :ok
  end

  @doc "Returns the current session ID, or nil if no session exists."
  def session_id, do: Process.get(@session_id_key)
  @doc "Loads the session from the cookie. Called by `Nex.Handler` at request start."
  def load_from_conn(%Plug.Conn{cookies: %Plug.Conn.Unfetched{}} = conn),
    do: conn |> Plug.Conn.fetch_cookies() |> load_from_conn()

  def load_from_conn(conn) do
    Process.delete(:nex_flash_snapshot)
    cookie = Map.get(conn.cookies, @cookie_name)
    Process.put(@session_id_key, if(cookie, do: verify_session_cookie(cookie)))
    Process.put(@dirty_key, false)
    conn
  end

  @doc "Persists the session cookie if a session was created or modified. Called by `Nex.Handler` before sending the response."
  def persist_to_conn(conn) do
    session_id = Process.get(@session_id_key)

    if session_id && Process.get(@dirty_key, true) do
      signed = Token.sign(Token.secret(:session), @salt, session_id)

      Nex.Cookie.put(@cookie_name, signed,
        max_age: ttl(),
        secure: Application.get_env(:nex_core, :session_secure_cookie, false)
      )
    end

    conn
  end

  @doc "Clears session state from the process dictionary. Called after response is sent."
  def clear_process_state do
    Process.delete(:nex_flash_snapshot)
    Process.delete(@dirty_key)
    Process.delete(@session_id_key)
  end

  @doc false
  def ensure_table do
    if StateTable.local?(), do: StateTable.ensure(@table)
  end

  defp table_get(nil, _key, default), do: default

  defp table_get(id, key, default) do
    ttl = ttl_ms()

    StateTable.run(@table, fn ->
      now = System.system_time(:millisecond)

      with {^id, data, expires_at} = row <- StateTable.lookup(@table, id, now),
           {:ok, value} <- Map.fetch(data, key) do
        if now + ttl != expires_at do
          StateTable.write(@table, row, {id, data, now + ttl})
        end

        value
      else
        _ -> default
      end
    end)
  end

  defp mark_dirty, do: Process.put(@dirty_key, true)
  defp ttl, do: Application.get_env(:nex_core, :session_ttl, @default_ttl_seconds)
  defp ttl_ms, do: ttl() * 1000

  defp get_or_create_session_id do
    case Process.get(@session_id_key) do
      nil ->
        id = Nex.Utils.generate_token()
        Process.put(@session_id_key, id)
        id

      id ->
        id
    end
  end

  defp verify_session_cookie(cookie) do
    case Token.verify(Token.secret(:session), @salt, cookie, ttl()) do
      {:ok, id} when is_binary(id) -> id
      _ -> nil
    end
  end
end
