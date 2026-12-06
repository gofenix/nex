defmodule Nex.Handler.StreamTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  import ExUnit.CaptureLog

  alias Nex.Handler.Stream
  alias Nex.Response

  describe "handle_sse_response/2" do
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
end
