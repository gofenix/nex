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
  def put(key, value) do
    session_id = get_or_create_session_id()
    ensure_table()
    put_value(session_id, StateTable.lookup(@table, session_id), key, value)
  end
  @doc "Updates a value in the current session using a function."
  def update(key, default, fun) do
    session_id = session_id()
    row = current_row(session_id)
    value = fun.(Map.get(StateTable.data(row), key, default))
    id = get_or_create_session_id()
    ensure_table()
    row = if id == session_id, do: row, else: StateTable.lookup(@table, id)
    put_value(id, row, key, value)
  end
  @doc "Deletes a key from the current session."
  def delete(key) do
    if StateTable.delete(@table, current_row(session_id()), key, &expiry/0), do: mark_dirty()
    :ok
  end
  @doc "Clears all data from the current session and deletes the session cookie."
  def clear do
    session_id = session_id()
    if session_id do
      ensure_table()
      :ets.delete(@table, session_id)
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
    Process.delete(@dirty_key)
    Process.delete(@session_id_key)
  end

  @doc false
  def ensure_table, do: StateTable.ensure(@table)
  defp current_row(nil), do: nil
  defp current_row(session_id) do
    ensure_table()
    StateTable.lookup(@table, session_id)
  end
  defp table_get(nil, _key, default), do: default
  defp table_get(session_id, key, default) do
    ensure_table()
    now = System.system_time(:millisecond)
    with {^session_id, data, expires_at} = row <- StateTable.lookup(@table, session_id, now),
         {:ok, value} <- Map.fetch(data, key) do
      new_expiry = now + ttl_ms()
      if new_expiry != expires_at do
        StateTable.write(@table, row, {session_id, data, new_expiry})
      end
      value
    else
      _ -> default
    end
  end
  defp put_value(id, row, key, value) do
    StateTable.put(@table, id, row, key, value, &expiry/0)
    mark_dirty()
    value
  end
  defp mark_dirty, do: Process.put(@dirty_key, true)
  defp ttl, do: Application.get_env(:nex_core, :session_ttl, @default_ttl_seconds)
  defp ttl_ms, do: ttl() * 1000
  defp expiry, do: System.system_time(:millisecond) + ttl_ms()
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
