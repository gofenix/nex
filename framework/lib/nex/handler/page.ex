defmodule Nex.Handler.Page do
  @moduledoc false

  import Plug.Conn
  require Logger

  alias Nex.Handler.{Errors, Layout, Responder}
  alias Nex.Response
  alias Phoenix.LiveView.Rendered

  @form ~r/(<form\b[^>]*>)(.*?)(<\/form\s*>)/is
  @write_form ~r/\s(?:method\s*=\s*["']?(?:post|put|patch|delete)(?=["'\s>]))/i
  @external_form ~r/\saction\s*=\s*["']?\s*(?:[a-z][a-z0-9+.-]*:|\/\/)/i
  @token_field ~r/<input\b[^>]*\sname\s*=\s*["']?_csrf_token(?=["'\s>])/i
  @page_field ~r/<input\b[^>]*\sname\s*=\s*["']?_nex_page_id(?=["'\s>])/i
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
      :error -> method_response(conn, :get, action_methods(path), "Page Not Found")
    end
  end

  def handle(conn, method, path) when method in [:post, :delete, :put, :patch] do
    with :ok <- Nex.CSRF.validate(conn),
         {:ok, module, action, params} <- Nex.RouteDiscovery.resolve(:action, path) do
      handle_page_action(conn, module, action, params)
    else
      :error ->
        method_response(
          conn,
          method,
          page_methods(path),
          "Action Not Found: #{List.last(path, "index")}"
        )

      {:error, :missing_token} ->
        Errors.send_error_page(conn, 403, "CSRF token missing", nil)

      {:error, :invalid_token} ->
        Errors.send_error_page(conn, 403, "CSRF token invalid", nil)
    end
  end

  def handle(conn, method, path) do
    method_response(conn, method, page_methods(path) ++ action_methods(path), "Page Not Found")
  end

  defp page_methods(path) do
    case Nex.RouteDiscovery.resolve(:pages, path) do
      {:ok, _, _} -> ["GET", "HEAD"]
      :error -> []
    end
  end

  defp action_methods(path) do
    case Nex.RouteDiscovery.resolve(:action, path) do
      {:ok, _, _, _} -> ["POST", "PUT", "PATCH", "DELETE"]
      :error -> []
    end
  end

  defp method_response(conn, _, [], message), do: Errors.send_error_page(conn, 404, message, nil)

  defp method_response(conn, method, allowed, _) do
    conn = put_resp_header(conn, "allow", Enum.join(allowed ++ ["OPTIONS"], ", "))

    if method == :options,
      do: send_resp(conn, 204, ""),
      else: Errors.send_error_page(conn, 405, "Method Not Allowed", nil)
  end

  def page_id_from_request(conn) do
    case List.keyfind(conn.req_headers, "x-nex-page-id", 0) do
      {_, id} ->
        id

      nil ->
        case conn.body_params do
          %{"_nex_page_id" => id} when is_binary(id) and id != "" -> id
          _ -> Nex.Utils.generate_hex(16)
        end
    end
  end

  defp handle_page_render(conn, module, path_params) do
    mode = Nex.Static.mode(module)

    if get_req_header(conn, "x-nex-prefetch") == ["true"] do
      if mode != :ssr, do: Nex.Static.prefetch(module, path_params, mode)
      conn |> put_resp_header("cache-control", "no-store") |> send_resp(204, "")
    else
      page_id = Nex.Store.generate_page_id()
      Nex.Store.set_page_id(page_id)
      csrf_token = Nex.CSRF.generate_token()

      if mode == :ssr do
        Nex.Flash.snapshot(conn)
        render_request(conn, module, path_params, page_id, csrf_token)
      else
        case Nex.Static.fetch(module, path_params, mode, page_id, csrf_token) do
          {:ok, html} ->
            conn |> put_resp_header("cache-control", "private, no-store") |> send_html(html)

          :not_found ->
            Errors.send_error_page(conn, 404, "Page Not Found", nil)
        end
      end
    end
  end

  defp render_request(conn, module, path_params, page_id, csrf_token) do
    req = Nex.Req.from_plug_conn(conn, path_params)

    if function_exported?(module, :__nex_events__, 0) do
      Nex.Live.render(conn, module, req)
    else
      render_http(conn, module, req, page_id, csrf_token)
    end
  end

  defp render_http(conn, module, req, page_id, csrf_token) do
    result =
      if function_exported?(module, :mount, 1),
        do: Nex.Handler.invoke(module, :mount, req),
        else: {:ok, %{}}

    case result do
      :bad_request ->
        Errors.send_error_page(conn, 400, "Bad Request", nil)

      {:ok, %Response{} = response} ->
        Responder.send_response(conn, response, mode: :mount)

      {:ok, assigns} when is_map(assigns) and not is_struct(assigns) ->
        render_page(conn, module, assigns, page_id, csrf_token)

      {:ok, other} ->
        raise ArgumentError,
              "#{inspect(module)}.mount/1 must return an assigns map or %Nex.Response{}, " <>
                "got: #{inspect(other)}"
    end
  end

  defp call_mount(module, req) do
    if function_exported?(module, :mount, 1), do: module.mount(req), else: %{}
  end

  @doc false
  def static_html(module, req, page_id, csrf_token) do
    case call_mount(module, req) do
      assigns when is_map(assigns) and not is_struct(assigns) ->
        page_html(module, assigns, page_id, csrf_token)

      _ ->
        raise ArgumentError, "Static #{inspect(module)}.mount/1 must return an assigns map"
    end
  end

  defp render_page(conn, module, assigns, page_id, csrf_token) do
    if function_exported?(module, :render, 1) do
      send_html(conn, page_html(module, assigns, page_id, csrf_token))
    else
      send_resp(conn, 500, "Page module missing render/1")
    end
  end

  @doc false
  def live_html(module, assigns, content, scripts, live_csrf) do
    page_id = Nex.Store.get_page_id()
    csrf_token = Nex.CSRF.get_token()
    assigns = Map.merge(assigns, %{_page_id: page_id, _csrf_token: csrf_token})

    Layout.page(module, assigns, content, fn ->
      [build_nex_script(page_id, csrf_token), scripts]
    end)
    |> inject_form_fields(csrf_token, page_id, live_csrf)
  end

  defp page_html(module, assigns, page_id, csrf_token) do
    assigns = Map.merge(assigns, %{_page_id: page_id, _csrf_token: csrf_token})
    content = Phoenix.HTML.Safe.to_iodata(module.render(assigns))

    Layout.page(module, assigns, content, fn -> build_nex_script(page_id, csrf_token) end)
    |> inject_form_fields(csrf_token, page_id)
  end

  defp send_html(conn, html),
    do: conn |> put_resp_content_type("text/html") |> send_resp(200, html)

  defp handle_page_action(conn, module, action, path_params) do
    Nex.Store.set_page_id(page_id_from_request(conn))
    req = Nex.Req.from_plug_conn(conn, path_params)
    req = if is_map(req.body), do: %{req | body: Map.delete(req.body, "_nex_page_id")}, else: req

    with {:ok, action_atom} <- Nex.Utils.safe_to_existing_atom(action),
         true <- function_exported?(module, action_atom, 1) do
      case Nex.Handler.invoke(module, action_atom, req) do
        {:ok, result} -> action_response(conn, module, action, result)
        :bad_request -> Errors.send_error_page(conn, 400, "Bad Request", nil)
      end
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

  defp inject_form_fields(html, csrf_token, page_id, live_csrf \\ nil) do
    meta = ~s(<meta name="csrf-token" content="#{live_csrf || csrf_token}" />)
    # A custom document can already include Nex.CSRF.meta_tag/0.
    html = String.replace(html, ~s(<meta name="csrf-token" content="#{csrf_token}" />), "")
    html = String.replace(html, "</head>", "#{meta}\n</head>", global: false)

    if :binary.match(html, @form_prefixes) == :nomatch do
      html
    else
      input = ~s(<input type="hidden" name="_csrf_token" value="#{csrf_token}">)
      page = ~s(<input type="hidden" name="_nex_page_id" value="#{page_id}">)

      Regex.replace(@form, html, fn form, opening, fields, closing ->
        if Regex.match?(@write_form, opening) and not Regex.match?(@external_form, opening) do
          token = if Regex.match?(@token_field, fields), do: "", else: input
          id = if Regex.match?(@page_field, fields), do: "", else: page
          [opening, token, id, fields, closing]
        else
          form
        end
      end)
    end
  end

  defp build_nex_script(page_id, csrf_token) do
    Nex.Navigation.script(
      page_id,
      csrf_token,
      if(Nex.Reloader.active?(), do: @reload_script, else: "")
    )
  end
end
