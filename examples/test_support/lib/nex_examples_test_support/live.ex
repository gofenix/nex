defmodule NexExamplesTestSupport.Live do
  @moduledoc "Connects to the example's running LiveView and submits protocol events."
  alias NexExamplesTestSupport.{Config, CookieJar, HTML, WebSocketClient}

  def join(config, html, jar) do
    token = HTML.first_attr(html, ~s(meta[name="csrf-token"]), "content")
    selector = "[data-phx-session]"
    id = HTML.first_attr(html, selector, "id")
    topic = "lv:" <> id
    root = Config.base_url(config)
    params = %{"_csrf_token" => token, "_mounts" => 0}
    query = URI.encode_query(Map.put(params, "vsn", "2.0.0"))
    url = Config.websocket_url(config, "/nex/live/websocket?" <> query)
    headers = [{"origin", root} | CookieJar.headers(jar)]

    {:ok, socket} =
      WebSockex.start_link(url, WebSocketClient, %{caller: self()}, extra_headers: headers)

    receive do
      {:ws_connected, ^socket} -> :ok
    after
      5000 -> raise "LiveView connection timed out"
    end

    payload = %{
      "session" => HTML.first_attr(html, selector, "data-phx-session"),
      "static" => HTML.first_attr(html, selector, "data-phx-static"),
      "params" => params,
      "url" => root <> "/"
    }

    live = {socket, topic}
    %{"rendered" => _} = request(live, "1", "phx_join", payload)
    live
  end

  def event(live, event, value, type \\ "click") do
    ref = Integer.to_string(System.unique_integer([:positive, :monotonic]) + 1)
    request(live, ref, "event", %{"type" => type, "event" => event, "value" => value})["diff"]
  end

  defp request({socket, topic}, ref, operation, payload) do
    :ok = WebSocketClient.send_text(socket, Jason.encode!(["1", ref, topic, operation, payload]))

    receive do
      {:ws_text, message} ->
        ["1", ^ref, ^topic, "phx_reply", %{"status" => "ok", "response" => response}] =
          Jason.decode!(message)

        response

      {:ws_disconnected, reason} ->
        raise "LiveView disconnected: #{inspect(reason)}"
    after
      5000 -> raise "LiveView response timed out"
    end
  end
end
