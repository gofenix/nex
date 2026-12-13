defmodule Nex.Handler.ResponderTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  import Phoenix.Component, only: [sigil_H: 2]

  alias Nex.Handler.Responder
  alias Nex.Response

  test "HTMX detection accepts any non-empty header value except false" do
    for values <- [[], [""], ["false"], ["", "false"]] do
      request = %{conn(:get, "/") | req_headers: Enum.map(values, &{"hx-request", &1})}
      refute Responder.htmx_request?(request)
    end

    for values <- [["true"], ["custom"], ["false", "", "true"]] do
      request = %{conn(:get, "/") | req_headers: Enum.map(values, &{"hx-request", &1})}
      assert Responder.htmx_request?(request)
    end
  end

  test "refresh falls back to the root when there is no request path" do
    request = conn(:get, "/") |> put_resp_header("hx-refresh", "true")
    request = %{request | request_path: ""}
    result = Responder.send_response(request, Nex.refresh())

    assert %{status: 302, resp_body: ""} = result
    assert get_resp_header(result, "location") == ["/"]
    assert get_resp_header(result, "hx-refresh") == []
  end

  test "redirect rewrites each supported status and removes a preexisting Location for HTMX" do
    for status <- [301, 302, 303, 307, 308] do
      request =
        conn(:get, "/")
        |> put_req_header("hx-request", "true")
        |> put_resp_header("location", "/old")

      result = Responder.send_response(request, Nex.redirect("/new", status: status))

      assert %{status: 200, resp_body: ""} = result
      assert get_resp_header(result, "hx-redirect") == ["/new"]
      assert get_resp_header(result, "location") == []
    end
  end

  test "mount error shorthand is only used for empty error responses in mount mode" do
    for {status, expected} <- [
          {401, "Unauthorized"},
          {403, "Forbidden"},
          {404, "Page Not Found"},
          {418, Plug.Conn.Status.reason_phrase(418)},
          {500, "Internal Server Error"}
        ] do
      request = conn(:get, "/")

      assert %{status: ^status, resp_body: ""} =
               Responder.send_response(request, Nex.status(status))

      result = Responder.send_response(request, Nex.status(status, nil), mode: :mount)
      assert result.status == status
      assert get_resp_header(result, "content-type") == ["text/html; charset=utf-8"]

      assert result.resp_body =~
               Phoenix.HTML.html_escape(expected) |> Phoenix.HTML.safe_to_string()
    end

    result =
      Responder.send_response(conn(:get, "/"), Nex.text("custom", status: 404), mode: :mount)

    assert %{status: 404, resp_body: "custom"} = result
  end

  test "rendered bodies default to HTML when the content type is unspecified" do
    assigns = %{message: "ok"}

    response = %Response{
      status: 201,
      body: ~H"<em>{@message}</em>",
      content_type: nil,
      headers: %{"X-Custom" => "value"}
    }

    result = Responder.send_response(conn(:get, "/"), response)
    assert %{status: 201, resp_body: "<em>ok</em>"} = result
    assert get_resp_header(result, "content-type") == ["text/html; charset=utf-8"]
    assert get_resp_header(result, "x-custom") == ["value"]
  end

  test "a unary body is treated as SSE even without an event-stream content type" do
    response = %Response{body: fn send -> send.("hello") end, content_type: nil}
    result = Responder.send_response(conn(:get, "/"), response)

    assert %{state: :chunked, status: 200, resp_body: "data: hello\n\n"} = result
    assert get_resp_header(result, "content-type") == ["text/event-stream; charset=utf-8"]
  end

  describe "regular responses" do
    test "sends a text response" do
      conn = conn(:get, "/")
      resp = %Response{status: 200, body: "hello", content_type: "text/plain"}

      result = Responder.send_response(conn, resp)

      assert result.status == 200
      assert result.resp_body == "hello"
      assert get_resp_header(result, "content-type") == ["text/plain; charset=utf-8"]
    end

    test "sends a JSON response and encodes non-binary body" do
      conn = conn(:get, "/")
      resp = %Response{status: 201, body: %{ok: true}, content_type: "application/json"}

      result = Responder.send_response(conn, resp)

      assert result.status == 201
      assert Jason.decode!(result.resp_body) == %{"ok" => true}
    end

    test "handles nil body as empty string" do
      conn = conn(:get, "/")
      resp = %Response{status: 204, body: nil, content_type: nil}

      result = Responder.send_response(conn, resp)

      assert result.status == 204
      assert result.resp_body == ""
    end

    test "applies custom headers" do
      conn = conn(:get, "/")

      resp = %Response{
        status: 200,
        body: "ok",
        content_type: "text/plain",
        headers: %{"X-Custom" => "value"}
      }

      result = Responder.send_response(conn, resp)

      assert get_resp_header(result, "x-custom") == ["value"]
    end

    test "encodes string literals in fast and normal JSON responses" do
      for opts <- [[], [headers: %{"x-demo" => "kept"}]], value <- ["hello", ~s({"id":42})] do
        resp = Responder.send_response(conn(:get, "/"), Nex.json(value, opts))
        assert Jason.decode!(resp.resp_body) == value
      end
    end

    test "mount errors preserve headers and honor an inactive HTMX request" do
      for value <- ["false", ""] do
        request = conn(:get, "/") |> put_req_header("hx-request", value)
        response = Nex.status(404) |> Nex.header("x-demo", "kept")
        result = Responder.send_response(request, response, mode: :mount)
        assert get_resp_header(result, "x-demo") == ["kept"]
        assert result.resp_body =~ "<html"
      end
    end

    test "HEAD on an event stream sends headers without running the producer" do
      resp = Nex.stream(fn _send -> send(self(), :started) end)
      result = Responder.send_response(conn(:head, "/"), resp)
      assert result.resp_body == ""
      assert hd(get_resp_header(result, "content-type")) =~ "text/event-stream"
      refute_received :started
    end

    test "passes through encoded JSON and non-JSON iodata" do
      json = ~s({"ok":true})
      assert Responder.send_response(conn(:get, "/"), Nex.raw_json(json)).resp_body == json

      response = %Response{body: ["i", ["odata"]], content_type: nil}
      assert Responder.send_response(conn(:get, "/"), response).resp_body == "iodata"
    end

    test "does not treat a redirect status without a Location header as a redirect" do
      request = conn(:get, "/") |> put_req_header("hx-request", "true")
      result = Responder.send_response(request, Nex.text("unchanged", status: 302))

      assert %{status: 302, resp_body: "unchanged"} = result
      assert get_resp_header(result, "hx-redirect") == []
    end
  end
end
