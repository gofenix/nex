defmodule Nex.Test do
  @moduledoc """
  Runs requests through `Nex.Router` using your application's Nex configuration.

  Use `use Nex.Test` in an ExUnit case to import the helpers and clear request
  state during setup. You can also import the helpers directly.

  Pass `:headers` as name-value pairs and `:cookies` as a map. Pass `from: conn`
  to carry cookies and the page ID into the next request. Page writes include a
  valid CSRF header by default. Set `csrf: false` to omit it, or pass a token string.
  """

  import ExUnit.Assertions
  import Plug.Conn

  defmacro __using__(_opts) do
    quote do
      import Nex.Test

      setup do
        Nex.Test.ensure_runtime()
        Nex.Test.clear_request_state()
      end
    end
  end

  @doc false
  def ensure_runtime do
    if Application.get_env(:nex_core, :app_module) == nil and Code.ensure_loaded?(Mix.Project) do
      case Mix.Project.config()[:app] do
        app when is_atom(app) and app not in [nil, :nex_core] ->
          Nex.Config.configure(app_module: app |> to_string() |> Macro.camelize())

        _ ->
          :ok
      end
    end

    if System.get_env("SECRET_KEY_BASE") == nil do
      System.put_env("SECRET_KEY_BASE", String.duplicate("nex_test_secret_", 4))
    end

    Nex.Session.ensure_table()
    :ok
  end

  @doc false
  def clear_request_state do
    Nex.Cookie.clear_process_state()
    Nex.Session.clear_process_state()
    Nex.Store.clear_process_dictionary()
    Process.delete(:csrf_token)
    Process.delete(:nex_last_stacktrace)
    Process.delete(:nex_sse_conn)
    :ok
  end

  @doc "Sends a GET request."
  def get(path, opts \\ []), do: request(:get, path, nil, opts, false)

  @doc "Sends a HEAD request."
  def head(path, opts \\ []), do: request(:head, path, nil, opts, false)

  @doc "Sends an OPTIONS request."
  def options(path, opts \\ []), do: request(:options, path, nil, opts, false)

  @doc "Sends an HTMX GET request."
  def hx_get(path, opts \\ []), do: request(:get, path, nil, opts, true)

  for method <- [:post, :put, :patch, :delete] do
    hx_method = :"hx_#{method}"
    verb = method |> Atom.to_string() |> String.upcase()

    @doc "Sends a #{verb} request with the given body parameters."
    def unquote(method)(path, body \\ %{}, opts \\ []),
      do: request(unquote(method), path, body, opts, false)

    @doc "Sends an HTMX #{verb} request with the given body parameters."
    def unquote(hx_method)(path, body \\ %{}, opts \\ []),
      do: request(unquote(method), path, body, opts, true)
  end

  defp request(method, path, body, opts, htmx?) do
    ensure_runtime()
    clear_request_state()

    try do
      conn = Plug.Test.conn(method, path, body)
      conn = carry_forward(conn, opts[:from])
      conn = if htmx?, do: put_req_header(conn, "hx-request", "true"), else: conn

      conn =
        Enum.reduce(Keyword.get(opts, :headers, []), conn, fn {name, value}, conn ->
          put_req_header(conn, String.downcase(name), value)
        end)

      conn
      |> put_cookies(Keyword.get(opts, :cookies, %{}))
      |> put_csrf(opts)
      |> Nex.Router.call(Nex.Router.init([]))
    after
      clear_request_state()
    end
  end

  defp carry_forward(conn, nil), do: conn

  defp carry_forward(conn, previous) do
    conn = Plug.Test.recycle_cookies(conn, previous)

    case page_id(previous) do
      nil -> conn
      id -> put_req_header(conn, "x-nex-page-id", id)
    end
  end

  defp page_id(conn) do
    case Regex.run(~r/dataset\.pageId\s*=\s*["']([^"']+)["']/, conn.resp_body || "") do
      [_, id] ->
        id

      nil ->
        List.first(
          get_resp_header(conn, "x-nex-page-id") ++ get_req_header(conn, "x-nex-page-id")
        )
    end
  end

  defp put_cookies(conn, cookies) do
    Enum.reduce(cookies, conn, fn {name, value}, conn ->
      Plug.Test.put_req_cookie(conn, name, value)
    end)
  end

  defp put_csrf(conn, opts) do
    default =
      conn.method in ["POST", "PUT", "PATCH", "DELETE"] and
        not match?(["api" | _], conn.path_info)

    case Keyword.get(opts, :csrf, default) do
      false -> conn
      true -> put_req_header(conn, "x-csrf-token", csrf_header(conn))
      token when is_binary(token) -> put_req_header(conn, "x-csrf-token", token)
    end
  end

  defp csrf_header(conn) do
    List.first(get_req_header(conn, "x-csrf-token")) || Nex.CSRF.generate_token()
  end

  @doc "Asserts the response status and returns the connection."
  def assert_status(conn, expected) do
    assert conn.status == expected
    conn
  end

  @doc "Asserts the response body contains a string or matches a regex."
  def assert_html(conn, expected) do
    assert conn.resp_body =~ expected
    conn
  end

  @doc "Asserts the response has a JSON content type and returns the decoded body."
  def assert_json(conn) do
    assert [content_type] = get_resp_header(conn, "content-type")
    assert {:ok, "application", "json", _} = Plug.Conn.Utils.media_type(content_type)
    Jason.decode!(conn.resp_body)
  end

  @doc "Asserts the redirect status and destination for the original request."
  def assert_redirect(conn, expected_path) do
    if Nex.Handler.Responder.htmx_request?(conn) do
      conn |> assert_status(200) |> assert_hx_header("hx-redirect", expected_path)
    else
      assert conn.status in 300..399
      assert get_resp_header(conn, "location") == [expected_path]
      conn
    end
  end

  @doc "Asserts the response header value and returns the connection."
  def assert_hx_header(conn, header_name, expected) do
    assert get_resp_header(conn, String.downcase(header_name)) == [expected]
    conn
  end
end
