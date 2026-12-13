defmodule Nex.Handler.Responder do
  @moduledoc false

  import Plug.Conn

  alias Nex.Handler.{Errors, Stream}
  alias Nex.Response
  alias Phoenix.LiveView.Rendered

  defdelegate htmx_request?(conn), to: Nex.HTMX, as: :request?

  def send_response(conn, result, opts \\ [])

  def send_response(conn, %Rendered{} = rendered, opts) do
    send_response(conn, Nex.html(rendered), opts)
  end

  def send_response(
        conn,
        %Response{content_type: "application/json", headers: headers} = resp,
        []
      )
      when headers == %{} and not is_function(resp.body, 1) and not is_struct(resp.body, Rendered) do
    conn
    |> put_resp_header("content-type", "application/json; charset=utf-8")
    |> send_resp(resp.status, encode("application/json", resp.body))
  end

  def send_response(conn, %Response{} = response, opts) do
    headers = normalize_headers(response.headers)
    %{status: status, body: body, content_type: content_type} = response

    cond do
      String.starts_with?(content_type || "", "text/event-stream") or is_function(body, 1) ->
        Stream.handle_sse_response(conn, %{response | headers: headers})

      headers["hx-refresh"] == "true" ->
        send_refresh(conn, headers, content_type)

      status in [301, 302, 303, 307, 308] and Map.has_key?(headers, "location") ->
        send_redirect(conn, status, headers, content_type)

      Keyword.get(opts, :mode) == :mount and status >= 400 and body in [nil, ""] ->
        conn
        |> put_headers(headers)
        |> Errors.send_error_page(status, status_message(status), nil)

      is_struct(body, Rendered) ->
        html = Phoenix.HTML.Safe.to_iodata(body) |> IO.iodata_to_binary()
        send_body(conn, status, headers, content_type || "text/html", html)

      true ->
        send_body(conn, status, headers, content_type, encode(content_type, body))
    end
  end

  defp encode("application/json", body) when not is_binary(body), do: Jason.encode!(body)
  defp encode(_content_type, body), do: body || ""
  defp normalize_headers(headers) when headers == %{}, do: headers
  defp normalize_headers(headers), do: Enum.reduce(headers, %{}, &normalize_header/2)

  defp normalize_header({key, value}, headers) do
    name = String.downcase(to_string(key))
    # A canonical key takes precedence over a differently cased spelling.
    if key == name, do: Map.put(headers, name, value), else: Map.put_new(headers, name, value)
  end

  defp send_refresh(conn, headers, content_type) do
    if htmx_request?(conn) do
      send_body(
        delete_resp_header(conn, "location"),
        200,
        Map.delete(headers, "location"),
        content_type,
        ""
      )
    else
      conn = delete_resp_header(conn, "hx-refresh")
      fallback_path = if conn.request_path in [nil, ""], do: "/", else: conn.request_path
      location = headers["location"] || fallback_path
      headers = headers |> Map.delete("hx-refresh") |> Map.put("location", location)
      send_body(conn, 302, headers, content_type, "")
    end
  end

  defp send_redirect(conn, status, headers, content_type) do
    if htmx_request?(conn) do
      conn = delete_resp_header(conn, "location")
      {location, headers} = Map.pop!(headers, "location")
      send_body(conn, 200, Map.put(headers, "hx-redirect", location), content_type, "")
    else
      send_body(conn, status, headers, content_type, "")
    end
  end

  defp put_headers(conn, headers) do
    Enum.reduce(headers, conn, fn {key, value}, acc ->
      put_resp_header(acc, key, to_string(value))
    end)
  end

  defp send_body(conn, status, headers, content_type, body) do
    conn = put_headers(conn, headers)
    conn = if content_type, do: put_resp_content_type(conn, content_type), else: conn
    send_resp(conn, status, body)
  end

  defp status_message(404), do: "Page Not Found"
  defp status_message(status), do: Plug.Conn.Status.reason_phrase(status)
end
