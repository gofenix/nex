defmodule Nex.Handler.Lifecycle do
  @moduledoc false

  import Plug.Conn

  def prepare(conn) do
    conn
    |> Nex.Cookie.load_from_conn()
    |> Nex.Session.load_from_conn()
    |> register_before_send(&cleanup/1)
  end

  defp final_page?(%{method: "GET", status: 200} = conn) do
    path = Enum.map(conn.path_info, &URI.decode/1)
    first = List.first(path)

    first not in ["api", "static", "assets", "ws"] and
      is_binary(Process.get(:nex_page_id)) and
      get_req_header(conn, "x-nex-prefetch") == [] and
      get_req_header(conn, "sec-purpose") != ["prefetch"] and
      match?(["text/html" <> _ | _], get_resp_header(conn, "content-type")) and
      Enum.all?(["hx-redirect", "hx-location", "hx-refresh", "location"], fn header ->
        get_resp_header(conn, header) == []
      end) and dynamic_page?(path)
  end

  defp final_page?(_), do: false

  defp dynamic_page?(path) do
    case Nex.RouteDiscovery.resolve(:pages, path) do
      {:ok, module, _} -> Nex.Static.mode(module) == :ssr
      :error -> false
    end
  end

  defp cleanup(conn) do
    if Nex.Session.session_id() && final_page?(conn), do: Nex.Flash.clear()
    conn = Nex.Session.persist_to_conn(conn)

    conn =
      if Process.get(:nex_pending_cookies) in [nil, []],
        do: conn,
        else: Nex.Cookie.apply_to_conn(conn)

    Nex.Store.clear_process_dictionary()
    Nex.Cookie.clear_process_state()
    Nex.Session.clear_process_state()
    conn
  end
end
