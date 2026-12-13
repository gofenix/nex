Code.require_file("test/fixtures/page_test/pages.exs")

defmodule Nex.Handler.PageTest do
  use ExUnit.Case, async: false
  import Plug.Test
  import Plug.Conn
  import ExUnit.CaptureLog

  alias Nex.Handler.Page

  defmodule MetadataApp.Pages.Document do
    def render(assigns) do
      """
      <html><head>
        <title>Default</title>
        <meta name="viewport" content="width=device-width">
        <meta name="description" content="old">
        <meta property="og:title" content="old">
        <link href="/old" rel="canonical">
      </head><body>#{assigns.inner_content}</body></html>
      """
    end
  end

  defmodule HeadPage do
    use Nex

    def head(assigns) do
      ~H"""
      <title>{@title} | Nex</title>
      <meta name="description" content={@description} />
      <meta property="og:title" content={@title} />
      <link rel="canonical" href="/new" />
      """
    end
  end

  setup do
    original_app = Application.get_env(:nex_core, :app_module)
    original_src = Application.get_env(:nex_core, :src_path)
    original_env = Application.get_env(:nex_core, :env)
    original_secret = System.get_env("SECRET_KEY_BASE")

    System.put_env(
      "SECRET_KEY_BASE",
      "test_secret_key_base_long_enough_for_phoenix_token_32chars"
    )

    Application.put_env(:nex_core, :app_module, "PageTestApp")
    Application.put_env(:nex_core, :src_path, "test/fixtures/page_test/src")
    Application.put_env(:nex_core, :env, :test)

    Nex.RouteDiscovery.clear_cache()
    Process.delete(:nex_pending_cookies)
    Process.delete(:nex_incoming_cookies)
    Process.delete(:nex_session_id)
    Process.delete(:nex_page_id)
    Process.delete(:csrf_token)

    # Ensure Store GenServer and ETS table exist.
    # The ETS table is owned by the GenServer; if it dies the table is deleted.
    if :ets.whereis(:nex_store) == :undefined do
      if Process.whereis(Nex.Store) do
        # GenServer alive but table missing — kill and restart
        Process.exit(Process.whereis(Nex.Store), :kill)
        Process.sleep(10)
      end

      Nex.Store.start_link()
      Process.sleep(10)
    end

    on_exit(fn ->
      if original_app do
        Application.put_env(:nex_core, :app_module, original_app)
      else
        Application.delete_env(:nex_core, :app_module)
      end

      if original_src do
        Application.put_env(:nex_core, :src_path, original_src)
      else
        Application.delete_env(:nex_core, :src_path)
      end

      if original_env do
        Application.put_env(:nex_core, :env, original_env)
      else
        Application.delete_env(:nex_core, :env)
      end

      if original_secret do
        System.put_env("SECRET_KEY_BASE", original_secret)
      else
        System.delete_env("SECRET_KEY_BASE")
      end
    end)

    :ok
  end

  # --- GET page render tests ---

  describe "GET / renders Index page through full pipeline" do
    test "returns 200 with rendered content wrapped in app and document layout" do
      conn = conn(:get, "/")
      result = Page.handle(conn, :get, [])

      assert result.status == 200
      assert hd(get_resp_header(result, "content-type")) =~ "text/html"
      # Index renders <h1>Home</h1>
      assert result.resp_body =~ "<h1>Home</h1>"
      # Pages.App wraps in <app>
      assert result.resp_body =~ "<app>"
      # Pages.Document provides custom <!DOCTYPE custom> and <title>
      assert result.resp_body =~ "<title>Home</title>"
    end

    test "injects an HTMX request listener that sets headers without rewriting the URL" do
      assert %{status: 200, resp_body: html} = Nex.Handler.handle(conn(:get, "/users/42"))

      assert html =~ "document.body.addEventListener('htmx:configRequest'"
      assert html =~ "evt.detail.headers['X-Nex-Page-Id'] = document.body.dataset.pageId"
      assert html =~ "evt.detail.headers['X-CSRF-Token'] = document.body.dataset.csrfToken"

      assert Regex.scan(~r/evt\.detail\.headers\['([^']+)'\]/, html, capture: :all_but_first) ==
               [["X-Nex-Page-Id"], ["X-CSRF-Token"]]

      refute html =~ "dataset.pagePath"
      refute html =~ "evt.detail.path"
    end

    test "injects csrf meta tag into <head>" do
      conn = conn(:get, "/")
      result = Page.handle(conn, :get, [])

      assert result.resp_body =~ ~s(<meta name="csrf-token")
    end

    test "injects csrf hidden inputs into mutating forms without changing GET forms" do
      assert %{status: 200, resp_body: html} = Nex.Handler.handle(conn(:get, "/no_mount"))
      [_, token] = Regex.run(~r/<meta name="csrf-token" content="([^"]+)"/, html)
      input = ~s(<input type="hidden" name="_csrf_token" value="#{token}">)

      [_, page_id] = Regex.run(~r/dataset\.pageId = "([^"]+)"/, html)
      fields = input <> ~s(<input type="hidden" name="_nex_page_id" value="#{page_id}">)
      assert html =~ ~s(<FoRm method="POST">#{fields}</FoRm>)
      assert html =~ ~s(<form hx-delete="/todos">#{fields}</form>)
      assert html =~ ~s(<form method="get"></form>)
      assert html =~ ~s(<FORM method="post" hx-post="/todos">#{fields}</FORM>)
    end
  end

  test "ordinary forms carry the same page ID as HTMX and headers take precedence" do
    form = conn(:post, "/increment", %{"_nex_page_id" => "form-page"})
    assert Page.page_id_from_request(form) == "form-page"
    assert Page.page_id_from_request(put_req_header(form, "x-nex-page-id", "header")) == "header"
  end

  test "the internal page id is not part of the submitted business data" do
    for htmx <- [true, false] do
      conn = conn(:post, "/users/42/save", %{"_nex_page_id" => "page", "text" => "abc"})
      conn = if htmx, do: put_req_header(conn, "hx-request", "true"), else: conn
      result = conn |> put_req_header("x-csrf-token", build_csrf_token()) |> Nex.Handler.handle()
      assert Jason.decode!(result.resp_body)["body"] == %{"text" => "abc"}
    end
  end

  test "head/1 augments existing and default documents and replaces the title" do
    for app <- ["PageTestApp", "WithoutDocument", MetadataApp] do
      Nex.Config.configure(app_module: app)
      assigns = %{title: "A & B", description: "X & Y"}
      html = Nex.Handler.Layout.page(HeadPage, assigns, "body", fn -> "" end)
      assert length(Regex.scan(~r/<title>/, html)) == 1
      assert html =~ "<title>A &amp; B | Nex</title>"
      assert html =~ ~s(<meta name="description" content="X &amp; Y")
      refute html =~ "old"
      assert html =~ ~s(href="/new")
      if app == MetadataApp, do: assert(html =~ ~s(name="viewport"))
      assert html =~ ~r/<head>.*description.*<\/head>/s
    end

    assert Nex.Handler.Layout.default_document("", "A < B") =~ "<title>A &lt; B</title>"
  end

  describe "GET page with mount redirect" do
    test "Nex.redirect/2 returns 302 with a Location header" do
      conn = conn(:get, "/redirect_test")
      result = Page.handle(conn, :get, ["redirect_test"])

      assert result.status == 302
      assert hd(get_resp_header(result, "location")) == "/login"
    end

    test "Nex.redirect/2 returns a custom status (301)" do
      conn = conn(:get, "/redirect_status")
      result = Page.handle(conn, :get, ["redirect_status"])

      assert result.status == 301
      assert hd(get_resp_header(result, "location")) == "/moved"
    end
  end

  describe "mount/1 request contract" do
    test "receives the request struct through the page handler and dispatcher" do
      for handle <- [&Page.handle(&1, :get, &1.path_info), &Nex.Handler.handle/1] do
        conn =
          conn(:get, "/users/42?id=query-id&tab=details")
          |> put_req_header("hx-request", "true")
          |> put_req_header("cookie", "theme=dark")

        assert %{status: 200, resp_body: html} = handle.(conn)
        assert html =~ "User 42"

        assert_received {:mounted_request,
                         %Nex.Req{
                           query: query,
                           headers: %{"hx-request" => "true"},
                           cookies: %{"theme" => "dark"},
                           method: "GET",
                           path: "/users/42",
                           body: nil
                         }}

        assert query == %{"id" => "42", "tab" => "details"}
      end
    end
  end

  describe "GET page with mount returning Nex.status(404)" do
    test "returns 404 error page" do
      conn = conn(:get, "/not_found")
      result = Nex.Handler.handle(conn)

      assert result.status == 404
      assert result.resp_body =~ "Page Not Found"
    end
  end

  describe "GET page with no mount function" do
    test "defaults to empty assigns and still renders" do
      conn = conn(:get, "/no_mount")
      result = Page.handle(conn, :get, ["no_mount"])

      assert result.status == 200
      assert result.resp_body =~ "<p>Hello world</p>"
    end
  end

  describe "GET unknown page path" do
    test "returns 404 error page" do
      conn = conn(:get, "/totally_missing")
      result = Page.handle(conn, :get, ["totally_missing"])

      assert result.status == 404
    end
  end

  # --- POST action tests ---

  defp build_csrf_token, do: Nex.CSRF.generate_token()

  defp response_request(:action, kind) do
    conn(:post, "/response_action?kind=#{kind}")
    |> put_req_header("x-csrf-token", build_csrf_token())
  end

  defp response_request(:api, kind), do: conn(:get, "/api/response?kind=#{kind}")

  describe "shared response pipeline through Nex.Handler" do
    test "redirects use the same status and headers for mounts, actions, and APIs" do
      for {kind, path, status, location} <- [
            {"redirect", "/redirect_test", 302, "/login"},
            {"permanent", "/redirect_status", 301, "/moved"}
          ],
          request <- [
            conn(:get, path),
            response_request(:action, kind),
            response_request(:api, kind)
          ],
          hx_request <- [nil, "", "false", "true"] do
        request =
          if hx_request, do: put_req_header(request, "hx-request", hx_request), else: request

        result = Nex.Handler.handle(request)

        if hx_request == "true" do
          assert result.status == 200
          assert get_resp_header(result, "hx-redirect") == [location]
          assert get_resp_header(result, "location") == []
        else
          assert result.status == status
          assert get_resp_header(result, "location") == [location]
          assert get_resp_header(result, "hx-redirect") == []
        end

        assert result.resp_body == ""
        assert get_resp_header(result, "hx-trigger") == ["navigating"]
      end
    end

    test "refreshes use HX-Refresh or redirect to the explicit or current path" do
      for entry <- [:action, :api], kind <- ["refresh", "refresh_current"] do
        request = response_request(entry, kind)
        standard = Nex.Handler.handle(request)
        htmx = request |> put_req_header("hx-request", "true") |> Nex.Handler.handle()
        location = if kind == "refresh", do: "/after", else: request.request_path

        assert %{status: 302, resp_body: ""} = standard
        assert get_resp_header(standard, "location") == [location]
        assert get_resp_header(standard, "hx-refresh") == []

        assert %{status: 200, resp_body: ""} = htmx
        assert get_resp_header(htmx, "hx-refresh") == ["true"]
        assert get_resp_header(htmx, "location") == []

        if kind == "refresh" do
          assert get_resp_header(standard, "x-custom") == ["refresh"]
          assert get_resp_header(htmx, "x-custom") == ["refresh"]
        end
      end
    end

    test "streams emit the same SSE frames from actions and APIs" do
      expected =
        "data: hello\n\ndata: {\"user\":\"alice\"}\n\n" <>
          "event: update\ndata: line 1\ndata: line 2\n\n"

      for entry <- [:action, :api] do
        result = entry |> response_request("stream") |> Nex.Handler.handle()

        assert %{state: :chunked, status: 200, resp_body: ^expected} = result
        assert get_resp_header(result, "content-type") == ["text/event-stream; charset=utf-8"]
        assert get_resp_header(result, "x-stream-id") == ["s1"]
        refute Process.get(:nex_sse_conn)
      end
    end

    test "bare and wrapped HEEx render the same escaped HTML from actions and APIs" do
      for entry <- [:action, :api], kind <- ["bare_heex", "wrapped_heex"] do
        result = entry |> response_request(kind) |> Nex.Handler.handle()

        assert %{status: 200, resp_body: "<b>Hello &lt;world&gt;</b>"} = result
        assert get_resp_header(result, "content-type") == ["text/html; charset=utf-8"]
      end
    end

    test "empty responses default to 200 and support status and header pipes" do
      for entry <- [:action, :api] do
        empty = entry |> response_request("empty") |> Nex.Handler.handle()
        assert %{status: 200, resp_body: ""} = empty
        assert get_resp_header(empty, "content-type") == ["text/html; charset=utf-8"]

        no_content = entry |> response_request("no_content") |> Nex.Handler.handle()
        assert %{status: 204, resp_body: ""} = no_content
        assert get_resp_header(no_content, "x-updated") == ["42"]
      end
    end

    test "rejects legacy or invalid action and API results with clear diagnostics" do
      Application.put_env(:nex_core, :env, :dev)

      for kind <- ~w(legacy_redirect legacy_redirect_status legacy_refresh legacy_empty
                     legacy_not_found legacy_method_not_allowed binary struct) do
        assert capture_log(fn ->
                 result = :action |> response_request(kind) |> Nex.Handler.handle()
                 assert result.status == 500
                 assert result.resp_body =~ "Page action must return %Nex.Response{}"
               end) =~ "Page action must return %Nex.Response{} or rendered HEEx"

        assert capture_log(fn ->
                 result = :api |> response_request(kind) |> Nex.Handler.handle()
                 assert result.status == 500
                 assert %{"details" => %{"hint" => hint}} = Jason.decode!(result.resp_body)
                 assert hint =~ "Return %Nex.Response{}"
                 assert hint =~ ~s(~H"...")
               end) =~ "Your API handler returned an invalid response type"
      end
    end

    test "mount rejects legacy values and structs, including bare HEEx" do
      for kind <- ~w(legacy_redirect legacy_redirect_status legacy_refresh legacy_empty
                     legacy_not_found bare_heex struct) do
        request = conn(:get, "/invalid_mount?kind=#{kind}")

        assert capture_log(fn ->
                 assert %{status: 500} = Nex.Handler.handle(request)
               end) =~ "mount/1 must return an assigns map or %Nex.Response{}"
      end
    end
  end

  for method <- [:post, :put, :patch] do
    test "#{method} action keeps parsed body params out of req.query" do
      method = unquote(method)
      body = %{"id" => "body-id", "tab" => "body-tab", "name" => "Alice"}

      conn =
        conn(method, "/users/42/save?id=query-id&tab=details", body)
        |> put_req_header("x-csrf-token", build_csrf_token())

      assert conn.params["name"] == "Alice"

      assert %{status: 200, resp_body: response} = Page.handle(conn, method, conn.path_info)

      assert Jason.decode!(response) == %{
               "query" => %{"id" => "42", "tab" => "details"},
               "body" => body
             }
    end
  end

  describe "POST actions via full handler" do
    test "action returning Nex.html() returns HTML response" do
      token = build_csrf_token()

      conn =
        conn(:post, "/increment", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["increment"])

      assert result.status == 200
      assert result.resp_body == "<p>incremented</p>"
    end

    test "action returning Nex.empty() returns 200 with an empty body" do
      token = build_csrf_token()

      conn =
        conn(:post, "/empty_action", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["empty_action"])

      assert result.status == 200
      assert result.resp_body == ""
    end

    test "Nex.redirect/2 sets an HX-Redirect header for HTMX" do
      token = build_csrf_token()

      conn =
        conn(:post, "/redirect_action", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")
        |> put_req_header("hx-request", "true")

      result = Page.handle(conn, :post, ["redirect_action"])

      assert result.status == 200
      assert hd(get_resp_header(result, "hx-redirect")) == "/home"
    end

    test "Nex.refresh/1 sets an HX-Refresh header for HTMX" do
      token = build_csrf_token()

      conn =
        conn(:post, "/refresh_action", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")
        |> put_req_header("hx-request", "true")

      result = Page.handle(conn, :post, ["refresh_action"])

      assert result.status == 200
      assert hd(get_resp_header(result, "hx-refresh")) == "true"
    end

    test "action returning Nex.json() returns JSON response" do
      token = build_csrf_token()

      conn =
        conn(:post, "/json_action", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["json_action"])

      assert result.status == 200
      assert Jason.decode!(result.resp_body) == %{"ok" => true}
    end
  end

  describe "POST CSRF validation" do
    test "missing CSRF token returns 403" do
      conn =
        conn(:post, "/increment", %{})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["increment"])
      assert result.status == 403
    end

    test "invalid CSRF token returns 403" do
      conn =
        conn(:post, "/increment", %{"_csrf_token" => "not_a_real_token"})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["increment"])
      assert result.status == 403
    end

    test "valid CSRF token via X-CSRF-Token header works" do
      token = build_csrf_token()

      conn =
        conn(:post, "/empty_action", %{})
        |> put_req_header("x-csrf-token", token)
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["empty_action"])
      assert result.status == 200
    end
  end

  describe "POST unknown action" do
    test "returns 404 for action not on module" do
      token = build_csrf_token()

      conn =
        conn(:post, "/nonexistent_action", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["nonexistent_action"])
      assert result.status == 404
    end

    test "returns 404 for unknown page path with action" do
      token = build_csrf_token()

      conn =
        conn(:post, "/totally_missing/delete", %{"_csrf_token" => token})
        |> put_req_header("referer", "/")

      result = Page.handle(conn, :post, ["totally_missing", "delete"])
      assert result.status == 404
    end
  end

  describe "explicit action routing" do
    test "a nested page referer cannot dispatch a single-segment action to that page" do
      request =
        conn(:post, "/save", %{"_csrf_token" => build_csrf_token()})
        |> put_req_header("referer", "http://localhost:4000/users/42")

      assert %{status: 404, resp_body: html} = Nex.Handler.handle(request)
      assert html =~ "Action Not Found"
    end

    test "a nested page referer does not hide an existing index action" do
      request =
        conn(:post, "/empty_action", %{"_csrf_token" => build_csrf_token()})
        |> put_req_header("referer", "http://localhost:4000/users/42")

      assert %{status: 200, resp_body: ""} = Nex.Handler.handle(request)
    end

    test "HTMX, standard forms, and direct handler calls all preserve the explicit path parameter" do
      path = "/users/42/save"
      token = build_csrf_token()
      router_opts = Nex.Router.init([])

      htmx =
        conn(:post, path, "name=Alice")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> put_req_header("hx-request", "true")
        |> put_req_header("referer", "http://localhost:4000/users/99")
        |> put_req_header("x-csrf-token", token)

      form =
        conn(:post, path, URI.encode_query(%{"_csrf_token" => token, "name" => "Alice"}))
        |> put_req_header("content-type", "application/x-www-form-urlencoded")

      direct = conn(:post, path, %{"_csrf_token" => token, "name" => "Alice"})

      for {request, handle} <- [
            {htmx, &Nex.Router.call(&1, router_opts)},
            {form, &Nex.Router.call(&1, router_opts)},
            {direct, &Nex.Handler.handle/1}
          ] do
        assert %{status: 200, resp_body: response} = handle.(request)

        assert %{"query" => %{"id" => "42"}, "body" => %{"name" => "Alice"}} =
                 Jason.decode!(response)
      end
    end

    test "missing actions on an existing page use the shared 404 response formats" do
      for action <- ["increment", "unknown_wp3_action_#{System.unique_integer([:positive])}"] do
        request = conn(:post, "/users/42/#{action}", %{"_csrf_token" => build_csrf_token()})
        message = "Action Not Found: #{action}"

        htmx = request |> put_req_header("hx-request", "true") |> Nex.Handler.handle()
        assert %{status: 404, resp_body: "<div" <> _} = htmx
        assert ["text/html" <> _] = get_resp_header(htmx, "content-type")
        assert htmx.resp_body =~ message
        refute htmx.resp_body =~ "<!DOCTYPE"

        json = request |> put_req_header("accept", "application/json") |> Nex.Handler.handle()
        assert %{status: 404} = json
        assert ["application/json" <> _] = get_resp_header(json, "content-type")
        assert Jason.decode!(json.resp_body) == %{"error" => message}

        browser = request |> put_req_header("accept", "text/html") |> Nex.Handler.handle()
        assert %{status: 404, resp_body: "<!DOCTYPE html>" <> _} = browser
        assert ["text/html" <> _] = get_resp_header(browser, "content-type")
        assert browser.resp_body =~ message
      end
    end
  end
end
