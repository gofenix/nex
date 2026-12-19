defmodule Nex.Handler.Stream do
  @moduledoc false

  import Plug.Conn
  require Logger

  def handle_sse_response(conn, response) do
    headers = [
      {"content-type", "text/event-stream; charset=utf-8"},
      {"cache-control", "no-cache, no-transform"},
      {"connection", "keep-alive"}
    ]

    conn =
      Enum.reduce(headers, conn, fn {key, value}, acc -> put_resp_header(acc, key, value) end)

    conn =
      Enum.reduce(response.headers, conn, fn {key, value}, acc ->
        put_resp_header(acc, String.downcase(to_string(key)), to_string(value))
      end)

    if conn.method == "HEAD" do
      send_resp(conn, response.status, "")
    else
      Process.put(:nex_sse_conn, send_chunked(conn, response.status))
      run_callback(response.body)
    end
  end

  defp run_callback(callback) do
    callback.(&send_event/1)
    Process.get(:nex_sse_conn)
  rescue
    error ->
      Logger.error(
        "SSE stream error: #{inspect(error)}\n#{Exception.format_stacktrace(__STACKTRACE__)}"
      )

      Process.get(:nex_sse_conn)
  catch
    :connection_closed ->
      Logger.debug("SSE connection closed by client")
      Process.get(:nex_sse_conn)
  after
    Process.delete(:nex_sse_conn)
  end

  defp send_event(data) do
    case chunk(Process.get(:nex_sse_conn), format_sse_chunk(data)) do
      {:ok, conn} ->
        Process.put(:nex_sse_conn, conn)
        conn

      {:error, :closed} ->
        throw(:connection_closed)
    end
  end

  defp format_sse_chunk({:raw, data}) when is_binary(data), do: data
  defp format_sse_chunk("data: " <> _ = data), do: data
  defp format_sse_chunk("event: " <> _ = data), do: data
  defp format_sse_chunk(data) when is_binary(data), do: frame_data(data)

  defp format_sse_chunk(%{event: event, data: data}) do
    name = to_string(event)

    if String.contains?(name, ["\r", "\n"]) do
      raise ArgumentError, "SSE event names cannot contain line breaks"
    end

    "event: " <> name <> "\n" <> frame_data(encode_sse_data(data))
  end

  defp format_sse_chunk(data) when is_map(data) or is_list(data),
    do: "data: #{Jason.encode!(data)}\n\n"

  defp frame_data(data) do
    lines = String.split(data, ["\r\n", "\r", "\n"])
    "data: " <> Enum.join(lines, "\ndata: ") <> "\n\n"
  end

  defp encode_sse_data(data) when is_binary(data), do: data
  defp encode_sse_data(data), do: Jason.encode!(data)
end
