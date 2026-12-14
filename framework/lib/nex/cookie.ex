defmodule Nex.Cookie do
  @moduledoc "Reads request cookies and queues cookie changes for the response."
  @pending_key :nex_pending_cookies
  @incoming_key :nex_incoming_cookies
  @defaults [http_only: true, secure: false, same_site: "Lax", path: "/"]
  @doc "Sets a response cookie and returns the supplied value."
  def put(name, value, opts \\ []) do
    queue(to_string(name), to_string(value), opts, false)
    value
  end
  @doc "Expires a response cookie immediately."
  def delete(name, opts \\ []) do
    queue(to_string(name), "", opts, true)
    :ok
  end

  @doc "Reads a request cookie or returns the default."
  def get(name, default \\ nil), do: Map.get(all(), to_string(name), default)
  @doc "Returns the cookies from the current request."
  def all, do: Process.get(@incoming_key, %{})
  @doc "Loads request cookies into the current process."
  def load_from_conn(%Plug.Conn{cookies: %Plug.Conn.Unfetched{}} = conn),
    do: conn |> Plug.Conn.fetch_cookies() |> load_from_conn()
  def load_from_conn(conn) do
    Process.put(@incoming_key, conn.cookies)
    conn
  end

  @doc "Applies queued cookie changes in call order. The last change for a name wins."
  def apply_to_conn(conn), do: List.foldr(Process.get(@pending_key, []), conn, &apply_cookie/2)
  @doc "Clears request cookies and queued changes from the current process."
  def clear_process_state do
    Process.delete(@pending_key)
    Process.delete(@incoming_key)
  end
  defp queue(name, value, opts, delete?) do
    fields = Map.new(@defaults, fn {key, default} -> {key, Keyword.get(opts, key, default)} end)
    cookie =
      Map.merge(fields, %{
        name: name,
        value: value,
        delete: delete?,
        domain: Keyword.get(opts, :domain),
        max_age: if(delete?, do: 0, else: Keyword.get(opts, :max_age))
      })
    Process.put(@pending_key, [cookie | Process.get(@pending_key, [])])
  end
  defp apply_cookie(cookie, conn) do
    opts = for {key, _} <- @defaults, do: {key, Map.fetch!(cookie, key)}
    optional =
      for key <- [:domain, :max_age],
          value <- [Map.fetch!(cookie, key)],
          value != nil,
          do: {key, value}
    Plug.Conn.put_resp_cookie(conn, cookie.name, cookie.value, optional ++ opts)
  end
end
