defmodule Nex.Handler.Api do
  @moduledoc false

  require Logger

  alias Nex.Handler.{Errors, Responder}
  alias Nex.Response
  alias Phoenix.LiveView.Rendered

  @response_hint ~s(Return %Nex.Response{} via Nex.json/2, Nex.html/2, Nex.text/2, Nex.empty/1, Nex.redirect/2, Nex.status/2, or Nex.stream/1, or return a ~H"..." template.)
  def handle(conn, method, ["api" | rest]), do: route(conn, method, rest)
  def handle(conn, method, path), do: route(conn, method, path)

  defp route(conn, method, path) do
    case Nex.RouteDiscovery.resolve_api(path) do
      {:ok, module, params, methods} -> handle_endpoint(conn, method, module, params, methods)
      :error -> Errors.send_json_error(conn, 404, "Not Found")
    end
  end

  defp handle_endpoint(conn, method, module, path_params, methods) do
    case Plug.Conn.get_req_header(conn, "x-nex-page-id") do
      [id | _] ->
        Nex.Store.set_page_id(id)

      [] ->
        case conn.body_params do
          %{"_nex_page_id" => id} when is_binary(id) and id != "" -> Nex.Store.set_page_id(id)
          _ -> Nex.Store.defer_page_id()
        end
    end

    method = if method == :head and :head not in methods, do: :get, else: method

    if method in methods and function_exported?(module, method, 1) do
      req = Nex.Req.from_plug_conn(conn, path_params)

      req =
        if is_map(req.body), do: %{req | body: Map.delete(req.body, "_nex_page_id")}, else: req

      case Nex.Handler.invoke(module, method, req) do
        {:ok, result} -> send_api_response(conn, result)
        :bad_request -> Errors.send_json_error(conn, 400, "Bad Request")
      end
    else
      allowed =
        Enum.filter(Nex.RouteDiscovery.api_methods(), fn verb ->
          verb == :options or verb in methods or (verb == :head and :get in methods)
        end)

      allow = Enum.map_join(allowed, ", ", &String.upcase(Atom.to_string(&1)))
      conn = Plug.Conn.put_resp_header(conn, "allow", allow)

      if method == :options,
        do: Plug.Conn.send_resp(conn, 204, ""),
        else: Errors.send_json_error(conn, 405, "Method Not Allowed")
    end
  end

  defp send_api_response(conn, response)
       when is_struct(response, Response) or is_struct(response, Rendered) do
    Responder.send_response(conn, response)
  end

  defp send_api_response(conn, other) do
    Logger.error("""
    [Nex] API Response Error!
    Your API handler returned an invalid response type.
    #{@response_hint}

    Received: #{inspect(other)}
    """)

    if Nex.Config.dev?() do
      Errors.send_json(conn, 500, %{
        error: "Internal Server Error: Invalid Response Type",
        details: %{
          message: "Your API handler returned an invalid response type",
          received_type: if(is_struct(other), do: inspect(other.__struct__), else: "unknown"),
          hint: @response_hint
        }
      })
    else
      Errors.send_json_error(conn, 500, "Internal Server Error")
    end
  end
end
