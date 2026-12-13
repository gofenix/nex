defmodule Nex.LiveEndpointTest do
  use ExUnit.Case, async: false

  defmodule Pages.Document do
    use Nex

    def render(assigns) do
      ~H"""
      <html>
        <head><title>{@title}</title>{meta_tag()}</head>
        <body>{raw(@inner_content)}</body>
      </html>
      """
    end
  end

  defmodule Pages.Index do
    use Nex.Page

    def mount(req), do: %{title: "Live counter", count: String.to_integer(req.query["initial"])}

    def render() do
      ~H"""
      <button phx-click="increment">{@count}</button>
      """
    end

    def increment(state), do: %{count: state.count + 1}
  end

  @moduletag :tmp_dir
  setup %{tmp_dir: src} = context do
    previous_origin = System.get_env("NEX_LIVE_ORIGIN")
    System.put_env(%{"NEX_LIVE_ORIGIN" => context[:origin]})
    on_exit(fn -> System.put_env(%{"NEX_LIVE_ORIGIN" => previous_origin}) end)

    keys = [:src_path, :app_module, :plugs, :env, Nex.Endpoint]
    previous = Keyword.take(Application.get_all_env(:nex_core), keys)

    on_exit(fn ->
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Application.put_all_env(nex_core: previous)
      Nex.RouteDiscovery.clear_cache()
    end)

    File.mkdir_p!(Path.join(src, "pages"))

    File.write!(
      Path.join(src, "pages/index.ex"),
      "defmodule Nex.LiveEndpointTest.Pages.Index do\n use Nex.Page\nend"
    )

    Nex.RouteDiscovery.clear_cache()

    start_supervised!(
      {Nex.Supervisor, src_path: src, app_module: __MODULE__, plugs: [], env: :prod}
    )

    :ok
  end

  test "the default origin follows the current connection" do
    assert Nex.Endpoint.config(:check_origin) == :conn
  end

  @tag origin: "https://app.example.com"
  @tag capture_log: true
  test "an exact public origin works across TLS termination and rejects other origins" do
    for {origin, rejected?} <- [
          {"https://app.example.com", false},
          {"http://app.example.com", true},
          {"https://app.example.com:4433", true},
          {"https://unrelated.example.com", true}
        ] do
      conn =
        Plug.Test.conn(:get, "http://localhost:4000/nex/live/websocket")
        |> Plug.Conn.put_req_header("origin", origin)
        |> Phoenix.Socket.Transport.check_origin(Phoenix.LiveView.Socket, Nex.Endpoint, [])

      assert conn.halted == rejected?
    end
  end

  test "malformed, wildcard and credentialed public origins fail at startup" do
    for origin <- [
          "",
          "http://",
          "//example.org",
          "wss://app.example.org",
          "https://*.example.org",
          "https://user:password@app.example.org",
          "https://example.org/path",
          "https://example.org?test",
          "https://example.org#frag",
          "https://example.org:",
          "https://example.org:65536",
          "https://foo..org"
        ] do
      System.put_env("NEX_LIVE_ORIGIN", origin)
      assert_raise ArgumentError, ~r/NEX_LIVE_ORIGIN/, &Nex.Endpoint.options/0
    end
  end

  test "renders the signed live page, session and bundled scripts through the Nex router" do
    conn = Plug.Test.conn(:get, "/?initial=7") |> Nex.Endpoint.call([])
    assert conn.status == 200
    assert conn.resp_body =~ "<title>Live counter</title>"
    assert conn.resp_body =~ ~s(phx-click="increment">7)
    assert conn.resp_body =~ "data-phx-session"
    assert conn.resp_body =~ "data-phx-static"
    assert conn.resp_cookies["_nex_live"].http_only
    assert Plug.Conn.get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert length(Regex.scan(~r/<meta name="csrf-token"/, conn.resp_body)) == 1

    [_, token] = Regex.run(~r/<meta name="csrf-token" content="([^"]+)"/, conn.resp_body)
    assert conn.resp_body =~ ~s(data-csrf="#{token}")
    refute conn.resp_body =~ ~s(<meta name="csrf-token" content="#{Nex.CSRF.get_token()}")

    for path <- ~w(/nex/phoenix.js /nex/live_view.js /nex/live.js) do
      assert conn.resp_body =~ ~s(src="#{path}")
      asset = Plug.Test.conn(:get, path) |> Nex.Endpoint.call([])
      assert asset.status == 200
      assert asset.resp_body != ""

      assert [<<"application/javascript", _::binary>>] =
               Plug.Conn.get_resp_header(asset, "content-type")
    end
  end

  test "the HTML token contains only route data and the private transport restores a session" do
    previous = System.get_env("SECRET_KEY_BASE")
    System.put_env("SECRET_KEY_BASE", String.duplicate("s", 64))

    on_exit(fn ->
      if previous,
        do: System.put_env("SECRET_KEY_BASE", previous),
        else: System.delete_env("SECRET_KEY_BASE")
    end)

    cookie = Nex.Token.sign(Nex.Token.secret(:session), "nex.session", "private-id")

    conn =
      Plug.Test.conn(:get, "/?initial=4")
      |> Plug.Test.put_req_cookie("_nex_session", cookie)
      |> Plug.Conn.put_req_header("authorization", "Bearer private-value")
      |> Nex.Endpoint.call([])

    assert conn.status == 200
    [_, token] = Regex.run(~r/data-phx-session="([^"]+)"/, conn.resp_body)
    assert {:ok, %{session: public}} = Phoenix.LiveView.Static.verify_token(Nex.Endpoint, token)
    assert public == %{"nex_path" => "/", "nex_query" => %{"initial" => "4"}}
    refute conn.resp_body =~ cookie

    incoming =
      Plug.Test.conn(:get, "/")
      |> Plug.Test.put_req_cookie("_nex_session", cookie)
      |> Plug.Test.put_req_cookie("_nex_live", conn.resp_cookies["_nex_live"].value)
      |> Map.put(:secret_key_base, Nex.Endpoint.config(:secret_key_base))
      |> Plug.Session.call(Plug.Session.init(Nex.Endpoint.session_options()))
      |> Plug.Conn.fetch_session()

    assert :ok = Nex.Live.restore_session(Plug.Conn.get_session(incoming))
    assert Nex.Session.session_id() == "private-id"
    Nex.Session.clear_process_state()

    # On reconnect after logout, the LiveView cookie alone must not restore a login.
    logged_out =
      Plug.Test.conn(:get, "/")
      |> Plug.Test.put_req_cookie("_nex_live", conn.resp_cookies["_nex_live"].value)
      |> Map.put(:secret_key_base, Nex.Endpoint.config(:secret_key_base))
      |> Plug.Session.call(Plug.Session.init(Nex.Endpoint.session_options()))
      |> Plug.Conn.fetch_session()

    assert :ok = Nex.Live.restore_session(Plug.Conn.get_session(logged_out))
    refute Nex.Session.session_id()
  end
end
