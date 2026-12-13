defmodule Nex.Live do
  @moduledoc false
  import Plug.Conn

  alias Nex.Endpoint

  defp scripts(csrf) do
    """
    <script defer src="/nex/phoenix.js"></script>
    <script defer src="/nex/live_view.js"></script>
    <script defer src="/nex/live.js" data-csrf="#{csrf}"></script>
    """
  end

  def render(conn, module, req) do
    conn =
      %{conn | secret_key_base: Endpoint.config(:secret_key_base)}
      |> put_private(:phoenix_endpoint, Endpoint)
      |> Plug.Session.call(Plug.Session.init(Endpoint.session_options()))
      |> fetch_session()
      |> Plug.CSRFProtection.call(Plug.CSRFProtection.init([]))
      |> put_resp_header("cache-control", "private, no-store")

    # LiveView's signed HTML token is public. Only include the current URL and query.
    session = %{"nex_path" => req.path, "nex_query" => req.query}
    csrf = Plug.CSRFProtection.get_csrf_token()

    case Phoenix.LiveView.Static.render(conn, module, session: session) do
      {:ok, content, assigns} ->
        html =
          Nex.Handler.Page.live_html(
            module,
            assigns,
            Phoenix.HTML.Safe.to_iodata(content),
            scripts(csrf),
            csrf
          )

        conn |> put_resp_content_type("text/html") |> send_resp(200, html)

      {:stop, %{redirected: {_, %{to: path}}}} ->
        Phoenix.Controller.redirect(conn, to: path)

      {:stop, %{redirected: {_, %{external: url}}}} ->
        Phoenix.Controller.redirect(conn, external: url)
    end
  end

  def restore_session(%{"nex_cookie" => cookie}) when is_binary(cookie) do
    Nex.Session.load_from_conn(%Plug.Conn{cookies: %{"_nex_session" => cookie}})
    :ok
  end

  def restore_session(_), do: :ok
end
