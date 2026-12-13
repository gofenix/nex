defmodule Nex.Endpoint.SocketSession do
  @moduledoc false
  @behaviour Plug.Session.Store

  defdelegate init(opts), to: Plug.Session.COOKIE
  defdelegate delete(conn, sid, opts), to: Plug.Session.COOKIE

  # Read the current HTTP cookie at the WebSocket handshake, including reconnects.
  # A signed LiveView DOM token must not retain a credential from an earlier login.
  def get(conn, cookie, opts) do
    {sid, session} = Plug.Session.COOKIE.get(conn, cookie, opts)
    {sid, Map.put(session, "nex_cookie", conn.cookies["_nex_session"])}
  end

  def put(conn, sid, session, opts),
    do: Plug.Session.COOKIE.put(conn, sid, Map.delete(session, "nex_cookie"), opts)
end

defmodule Nex.Endpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :nex_core

  @session [
    store: Nex.Endpoint.SocketSession,
    key: "_nex_live",
    signing_salt: "Nex.Live.Sign",
    encryption_salt: "Nex.Live.Encrypt",
    same_site: "Lax",
    http_only: true
  ]

  socket("/nex/live", Phoenix.LiveView.Socket,
    websocket: [log: false, connect_info: [session: @session]],
    longpoll: false
  )

  plug(:assets)
  plug(Nex.Router)

  def session_options do
    if Application.get_env(:nex_core, :session_secure_cookie, false),
      do: Keyword.put(@session, :secure, true),
      else: @session
  end

  def options do
    # Without a configured secret, sessions are valid only for this server lifetime.
    secret =
      case System.get_env("SECRET_KEY_BASE") do
        nil -> :crypto.strong_rand_bytes(64)
        _ -> Nex.Token.secret(:session)
      end

    [
      server: false,
      check_origin: check_origin(System.get_env("NEX_LIVE_ORIGIN")),
      pubsub_server: Nex.PubSub,
      secret_key_base: :crypto.hash(:sha512, secret) |> Base.encode64(),
      live_view: [signing_salt: "Nex.LiveView"]
    ]
  end

  defp check_origin(nil), do: :conn

  defp check_origin(origin) do
    with {:ok,
          %URI{
            scheme: scheme,
            host: host,
            port: port,
            path: nil,
            userinfo: nil,
            query: nil,
            fragment: nil
          }} <- URI.new(origin),
         true <- scheme in ["http", "https"] and port in 1..65535,
         true <- is_binary(host) and valid_host?(host),
         false <- String.ends_with?(origin, ":") do
      [String.downcase(origin)]
    else
      _ ->
        raise ArgumentError,
              "NEX_LIVE_ORIGIN must be an exact HTTP(S) origin, e.g. https://app.example.com"
    end
  end

  defp valid_host?(host) do
    if String.contains?(host, ":") do
      match?({:ok, _}, :inet.parse_ipv6_address(String.to_charlist(host)))
    else
      byte_size(host) <= 253 and
        Enum.all?(
          String.split(host, "."),
          &Regex.match?(~r/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i, &1)
        )
    end
  end

  @bootstrap """
  (() => {
    const csrf = document.currentScript.dataset.csrf;
    const socket = new LiveView.LiveSocket("/nex/live", Phoenix.Socket, {
      params: {_csrf_token: csrf}
    });
    socket.connect();
  })();
  """

  defp assets(%{method: method, path_info: ["nex", name]} = conn, _opts)
       when method in ["GET", "HEAD"] and name in ["phoenix.js", "live_view.js", "live.js"] do
    conn =
      conn
      |> put_resp_content_type("application/javascript")
      |> put_resp_header("cache-control", "no-cache")

    case name do
      "phoenix.js" ->
        send_file(conn, 200, Application.app_dir(:phoenix, "priv/static/phoenix.min.js"))

      "live_view.js" ->
        send_file(
          conn,
          200,
          Application.app_dir(:phoenix_live_view, "priv/static/phoenix_live_view.min.js")
        )

      "live.js" ->
        send_resp(conn, 200, @bootstrap)
    end
    |> halt()
  end

  defp assets(conn, _opts), do: conn
end
