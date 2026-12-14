defmodule Chat.E2ETest do
  use Chat.ExampleCase
  alias NexExamplesTestSupport.Live

  test "two clients see room presence, typing, scoped messages and reconnection", %{
    client: client,
    example_config: config
  } do
    {first, jar} = HTTP.get(client, "/")
    {second, other_jar} = HTTP.get(client, "/")
    assert first.body =~ "Join chat"
    alice = connect(config, first.body, jar)
    bob = connect(config, second.body, other_jar)
    assert event(alice, "join", %{"name" => "Alice"}) =~ "general"
    assert event(bob, "join", %{"name" => "alice"}) =~ "nickname is taken"
    assert event(bob, "join", %{"name" => "Bob"}) =~ "Alice"
    assert push(alice) =~ "Bob"
    event(alice, "typing", %{"text" => "Hi"})
    assert push(bob) =~ "Alice is typing"
    event(alice, "post", %{"name" => "Spoof", "text" => "Hello Bob"})
    message = push(bob)
    assert message =~ "Hello Bob"
    assert message =~ "Alice"
    refute message =~ "Spoof"
    assert push(alice) =~ "Hello Bob"
    refute push(bob) =~ "is typing"

    assert event(bob, "switch", %{"room" => "random"}) =~ "random"
    refute push(alice) =~ "Bob"
    event(alice, "post", %{"text" => "General only"})
    assert push(alice) =~ "General only"
    refute_receive {:diff, ^bob, _}, 300
    assert event(bob, "switch", %{"room" => "general"}) =~ "General only"
    assert push(alice) =~ "Bob"

    send(bob, :close)
    refute push(alice) =~ "Bob"
    resumed = connect(config, second.body, other_jar)
    assert push(alice) =~ "Bob"
    event(resumed, "post", %{"text" => "Back online"})
    assert push(alice) =~ "Back online"
    send(resumed, :close)
    send(alice, :close)
  end

  # Give each connection its own mailbox so asynchronous pushes never consume replies.
  defp connect(config, html, jar) do
    owner = self()

    pid =
      spawn_link(fn ->
        live = Live.join(config, html, jar)
        send(owner, {:connected, self()})
        listen(owner, live)
      end)

    assert_receive {:connected, ^pid}, 5000
    pid
  end

  defp listen(owner, {socket, topic} = live) do
    receive do
      :close ->
        WebSocketClient.close(socket)

      {:event, payload} ->
        WebSocketClient.send_text(socket, Jason.encode!(["1", "2", topic, "event", payload]))
        listen(owner, live)

      {:ws_text, json} ->
        case Jason.decode!(json) do
          [_, _, ^topic, "diff", data] ->
            send(owner, {:diff, self(), inspect(data)})

          [_, _, ^topic, "phx_reply", %{"status" => "ok", "response" => data}] ->
            send(owner, {:reply, self(), inspect(data)})
        end

        listen(owner, live)
    after
      10000 -> WebSocketClient.close(socket)
    end
  end

  defp event(pid, name, params) do
    {type, value} =
      if name == "switch", do: {"click", params}, else: {"form", URI.encode_query(params)}

    send(pid, {:event, %{"event" => name, "type" => type, "value" => value}})
    assert_receive {:reply, ^pid, data}, 3000
    data
  end

  defp push(pid) do
    assert_receive {:diff, ^pid, data}, 3000
    data
  end
end
