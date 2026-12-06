defmodule Nex.Handler.Page do
  @moduledoc false

  import Plug.Conn
  require Logger

  alias Nex.Handler.{Errors, Layout, Responder}
  alias Nex.Response
  alias Phoenix.LiveView.Rendered

  @form_csrf_regex ~r/<form\b(?=(?:([^>]*\bmethod=["'](?:post|put|patch|delete)["'])|))(?=(?:([^>]*\bhx-(?:post|put|patch|delete)=["'][^"']*["'])|))[^>]*>/i
  @form_prefixes for f <- ["f", "F"],
                     o <- ["o", "O"],
                     r <- ["r", "R"],
                     m <- ["m", "M"],
                     do: "<" <> f <> o <> r <> m
  @reload_script """
    (function connect() {
      const protocol = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
      const ws = new WebSocket(protocol + '//' + window.location.host + '/nex/live-reload-ws');
      ws.onmessage = (event) => {
        if (JSON.parse(event.data).reload) {
          console.log('[Nex] File changed, reloading...');
          window.location.reload();
        }
      };
      ws.onerror = () => console.log('[Nex] WebSocket error');
      ws.onclose = () => setTimeout(connect, 2000);
    })();
  """

  def handle(conn, :get, path) do
    case Nex.RouteDiscovery.resolve(:pages, path) do
      {:ok, module, params} -> handle_page_render(conn, module, params)
      :error -> Errors.send_error_page(conn, 404, "Page Not Found", nil)
    end
  end

  def handle(conn, method, path) when method in [:post, :delete, :put, :patch] do
    with :ok <- Nex.CSRF.validate(conn),
         {:ok, module, action, params} <- Nex.RouteDiscovery.resolve(:action, path) do
      handle_page_action(conn, module, action, params)
    else
      :error -> Errors.send_error_page(conn, 404, "Action Not Found", nil)
      {:error, :missing_token} -> Errors.send_error_page(conn, 403, "CSRF token missing", nil)
      {:error, :invalid_token} -> Errors.send_error_page(conn, 403, "CSRF token invalid", nil)
    end
  end

  def handle(conn, _method, _path) do
    Errors.send_error_page(conn, 405, "Method Not Allowed", nil)
  end

  def page_id_from_request(conn) do
    case List.keyfind(conn.req_headers, "x-nex-page-id", 0) do
      {_, id} -> id
      nil -> Nex.Utils.generate_hex(16)
    end
  end
  defp handle_page_render(conn, module, path_params) do
    page_id = Nex.Store.generate_page_id()
    Nex.Store.set_page_id(page_id)
    csrf_token = Nex.CSRF.generate_token()
    req = Nex.Req.from_plug_conn(conn, path_params)
    case call_mount(module, req) do
      %Response{} = response ->
        Responder.send_response(conn, response, mode: :mount)
      assigns when is_map(assigns) and not is_struct(assigns) ->
        render_page(conn, module, assigns, page_id, csrf_token)
      other ->
        raise ArgumentError,
              "#{inspect(module)}.mount/1 must return an assigns map or %Nex.Response{}, " <>
                "got: #{inspect(other)}"
    end
  end
  defp call_mount(module, req) do
    if function_exported?(module, :mount, 1), do: module.mount(req), else: %{}
  end
  defp render_page(conn, module, assigns, page_id, csrf_token) do
    if function_exported?(module, :render, 1) do
      assigns = Map.merge(assigns, %{_page_id: page_id, _csrf_token: csrf_token})
      content = Phoenix.HTML.Safe.to_iodata(module.render(assigns))
      html =
        Layout.page(module, assigns, content, fn -> build_nex_script(page_id, csrf_token) end)
      conn |> put_resp_content_type("text/html") |> send_resp(200, inject_csrf(html, csrf_token))
    else
      send_resp(conn, 500, "Page module missing render/1")
    end
  end
  defp handle_page_action(conn, module, action, path_params) do
    Nex.Store.set_page_id(page_id_from_request(conn))
    req = Nex.Req.from_plug_conn(conn, path_params)
    with {:ok, action_atom} <- Nex.Utils.safe_to_existing_atom(action),
         true <- function_exported?(module, action_atom, 1) do
      action_response(conn, module, action, apply(module, action_atom, [req]))
    else
      _ -> Errors.send_error_page(conn, 404, "Action Not Found: #{action}", nil)
    end
  end
  defp action_response(conn, _module, _action, response)
       when is_struct(response, Response) or is_struct(response, Rendered),
       do: Responder.send_response(conn, response)
  defp action_response(conn, module, action, other) do
    message = "Page action must return %Nex.Response{} or rendered HEEx"
    Logger.error("[Nex] #{inspect(module)}.#{action}/1: #{message}, got: #{inspect(other)}")
    Errors.send_error_page(conn, 500, message, nil)
  end
  defp inject_csrf(html, csrf_token) do
    meta = ~s(<meta name="csrf-token" content="#{csrf_token}" />)
    html = String.replace(html, "</head>", "#{meta}\n</head>", global: false)
    if :binary.match(html, @form_prefixes) == :nomatch do
      html
    else
      input = ~s(<input type="hidden" name="_csrf_token" value="#{csrf_token}">)
      Regex.replace(@form_csrf_regex, html, fn form, method, htmx ->
        [form, if(method == "", do: "", else: input), if(htmx == "", do: "", else: input)]
      end)
    end
  end
  defp build_nex_script(page_id, csrf_token) do
    base_script = """
    <script>
      document.body.dataset.pageId = "#{page_id}";
      document.body.dataset.csrfToken = "#{csrf_token}";
      document.body.addEventListener('htmx:configRequest', function(evt) {
        evt.detail.headers['X-Nex-Page-Id'] = document.body.dataset.pageId;
        evt.detail.headers['X-CSRF-Token'] = document.body.dataset.csrfToken;
      });
    """
    [base_script, if(Nex.Reloader.enabled?(), do: @reload_script, else: ""), "</script>"]
  end
end
