defmodule Nex.Handler.WebSocket do
  @moduledoc false

  alias Nex.Handler.Errors

  def handle_live_reload(conn),
    do: Errors.send_json(conn, 200, %{time: Nex.Reloader.last_reload_time()})

  def handle_user_websocket(conn, path) do
    conn = Plug.Conn.fetch_query_params(conn)
    with {:ok, module, params} <- Nex.RouteDiscovery.resolve(:api, tl(path)),
         true <- function_exported?(module, :handle_message, 2) do
      state =
        module.initial_state(%{
          cookies: Nex.Cookie.all(),
          params: params,
          path: conn.request_path,
          query: Map.merge(conn.query_params, params)
        })
      WebSockAdapter.upgrade(conn, Nex.WebSocket.Adapter, {module, state}, [])
    else
      _ -> Errors.send_error_page(conn, 404, "Not Found", nil)
    end
  end
end
