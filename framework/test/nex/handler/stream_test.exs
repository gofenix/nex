defmodule Nex.Handler.StreamTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  import ExUnit.CaptureLog

  alias Nex.Handler.Stream
  alias Nex.Response

  describe "handle_sse_response/2" do
    test "keeps mixed line endings and empty lines in one plain event" do
      assert stream(["a\r\nb\rc\n\nevent: x\n"]) ==
               "data: a\ndata: b\ndata: c\ndata: \ndata: event: x\ndata: \n\n"
    end

    test "frames named data including trailing empty lines" do
      assert stream([%{event: "update", data: "data: a\r\nb\rc\r\r"}]) ==
               "event: update\ndata: data: a\ndata: b\ndata: c\ndata: \ndata: \n\n"
    end

    test "preserves empty and blank-only payloads" do
      assert stream(["", "\n\n", %{event: "empty", data: "\r\n"}]) ==
               "data: \n\ndata: \ndata: \ndata: \n\nevent: empty\ndata: \ndata: \n\n"
    end

    test "passes raw bytes and legacy preframed strings through unchanged" do
      assert stream([{:raw, <<255>>}, "data: a\n\n", "event: x\r\ndata: b\r\n\r\n"]) ==
               <<255>> <> "data: a\n\nevent: x\r\ndata: b\r\n\r\n"
    end

    test "rejects line breaks in event names before writing the event" do
      for separator <- ["\r", "\n", "\r\n"] do
        assert capture_log(fn ->
                 assert stream(["ok", %{event: "x#{separator}data: y", data: "bad"}]) ==
                          "data: ok\n\n"
               end) =~ "SSE event names cannot contain line breaks"

        refute Process.get(:nex_sse_conn)
      end
    end

    test "streams SSE formatted chunks" do
      conn = conn(:get, "/")

      resp = %Response{
        status: 200,
        content_type: "text/event-stream",
        body: fn send_fn ->
          send_fn.("hello")
          send_fn.(%{event: "update", data: %{id: 1}})
          send_fn.(%{user: "alice"})
        end
      }

      result = Stream.handle_sse_response(conn, resp)

      assert result.status == 200

      assert result.resp_body ==
               "data: hello\n\nevent: update\ndata: {\"id\":1}\n\ndata: {\"user\":\"alice\"}\n\n"

      refute Process.get(:nex_sse_conn)
      assert get_resp_header(result, "content-type") == ["text/event-stream; charset=utf-8"]
      assert get_resp_header(result, "cache-control") == ["no-cache, no-transform"]
      assert get_resp_header(result, "connection") == ["keep-alive"]
    end

    test "handles SSE with custom headers" do
      conn = conn(:get, "/")

      resp = %Response{
        status: 200,
        content_type: "text/event-stream",
        headers: %{"X-Stream-ID" => "s1"},
        body: fn _send_fn -> :ok end
      }

      result = Stream.handle_sse_response(conn, resp)
      assert get_resp_header(result, "x-stream-id") == ["s1"]
    end

    test "catches errors inside the streaming callback" do
      conn = conn(:get, "/")

      resp = %Response{
        status: 200,
        content_type: "text/event-stream",
        body: fn send_fn ->
          send_fn.("first chunk")
          raise "boom"
        end
      }

      assert capture_log(fn ->
               result = Stream.handle_sse_response(conn, resp)
               assert %{status: 200, resp_body: "data: first chunk\n\n"} = result
             end) =~ "SSE stream error"

      refute Process.get(:nex_sse_conn)
    end
  end

  defp stream(events) do
    response = %Response{status: 200, body: fn send_fn -> Enum.each(events, send_fn) end}
    Stream.handle_sse_response(conn(:get, "/"), response).resp_body
  end
end
