# Real-time updates

Use LiveView when an Elixir page owns the UI. A click updates one connected view. To update several open views, subscribe them to a topic and broadcast changes.

## Share updates across tabs

Visit [Chat](/examples/chat) and click **Open second window** to share the same invite. Select the same room in both windows. Send a message in one tab and look for it in the other.

The project in `examples/chat` uses native LiveView callbacks. Subscribe only on the connected mount or when joining a room. Unsubscribe when switching rooms. Check access before joining or broadcasting.

```elixir
def mount(_params, _session, socket) do
  if connected?(socket), do: Phoenix.PubSub.subscribe(Nex.PubSub, "updates")
  {:ok, assign(socket, latest: nil)}
end

def handle_info({:update, text}, socket) do
  {:noreply, assign(socket, latest: text)}
end
```

Send an update from another process with `Phoenix.PubSub.broadcast(Nex.PubSub, "updates", {:update, "Published"})`. Render `{@latest}` in HEEx. PubSub delivers messages to current subscribers. Persist history separately if a reconnect must recover missed messages.

## Choose a transport

- [LiveView](/docs/core_liveview_guide) handles interactive browser pages and rendered changes.
- [Server-sent events](/docs/ext_sse_guide) stream updates from an HTTP endpoint to a client.
- [WebSockets](/docs/ext_websocket_rate_limit_guide) let you define a separate message protocol for a custom client.
