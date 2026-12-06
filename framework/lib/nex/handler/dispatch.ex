defmodule Nex.Handler.Dispatch do
  @moduledoc "Dispatches requests to Nex handlers and serves static files from `priv/static`."

  alias Nex.Handler.{Api, Errors, Page, WebSocket}
  def route(conn, _method, ["nex", "live-reload-ws"]),
    do: WebSockAdapter.upgrade(conn, Nex.LiveReloadSocket, %{}, [])

  def route(conn, _method, ["nex", "live-reload"]), do: WebSocket.handle_live_reload(conn)
  def route(conn, _method, ["static" | _]), do: serve_static(conn)
  def route(conn, _method, ["ws" | _] = path), do: WebSocket.handle_user_websocket(conn, path)
  def route(conn, method, ["api" | _] = path), do: Api.handle(conn, method, path)
  def route(conn, method, path), do: Page.handle(conn, method, path)
  defp serve_static(conn) do
    case Plug.Static.call(conn, static_opts()) do
      %Plug.Conn{halted: true} = conn -> conn
      conn -> Errors.send_error_page(conn, 404, "File Not Found", nil)
    end
  end
  defp static_opts do
    priv_dir = Nex.Config.priv_dir()
    app_module = Nex.Config.app_module()
    key = {__MODULE__, :static_opts}
    case :persistent_term.get(key, nil) do
      {^priv_dir, ^app_module, opts} ->
        opts
      _ ->
        dir = find_static_dir(priv_dir, app_module)
        # Plug.Static handles missing files, including a directory created after startup.
        opts = Plug.Static.init(at: "/static", from: dir, gzip: false)
        :persistent_term.put(key, {priv_dir, app_module, opts})
        opts
    end
  end
  defp find_static_dir(nil, app_module) do
    otp_app =
      app_module |> String.split(".") |> hd() |> Macro.underscore() |> String.to_existing_atom()
    case :code.priv_dir(otp_app) do
      {:error, _} -> default_static_dir()
      priv -> Path.join(to_string(priv), "static")
    end
  rescue
    _ -> default_static_dir()
  end
  defp find_static_dir(priv_dir, _) do
    Path.join(priv_dir, "static")
  rescue
    _ -> default_static_dir()
  end
  defp default_static_dir, do: Path.join(File.cwd!(), "priv/static")
end
