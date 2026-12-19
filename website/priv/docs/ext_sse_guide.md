# Server-Sent Events (SSE)

Nex provides native support for Server-Sent Events (SSE), allowing the server to push real-time updates to the browser. This is extremely useful for building chat applications, notification systems, or AI streaming responses.

## 1. Core Concepts

SSE is a unidirectional push protocol. Compared to WebSockets, it is more lightweight, firewall-friendly, and can be used with zero configuration in Nex.

*   **`Nex.stream/1`**: The unified interface for streaming responses.
*   **Zero-transform Push**: You can push strings, Maps, or Lists. Nex automatically handles serialization and follows the SSE protocol format.

## 2. Streaming from an API

Call `Nex.stream/1` within an API handler to start a stream.

### Example: AI Chat Stream (Mock)

Define the GET handler for `/api/chat_stream` in `src/api/chat_stream.ex`.

```elixir
def get(req) do
  msg = Map.get(req.query, "message", "Hello")

  Nex.stream(fn send ->
    # Push a "thinking" indicator
    send.("AI is thinking...")
    
    # Simulate streaming generation
    "This is a streaming response to: #{msg}."
    |> String.graphemes()
    |> Enum.each(fn char ->
      send.(char)
      Process.sleep(50)
    end)

    send.(%{event: "done", data: ""})
  end)
end
```

## 3. SSE Protocol Details

The `send` function supports multiple data formats:

*   **Plain Text**: `send.("hello")` -> `data: hello\n\n`
*   **JSON Object**: `send.(%{id: 1, status: "ok"})` -> `data: {"id":1,"status":"ok"}\n\n`
*   **Custom Events**: `send.(%{event: "my_event", data: "payload"})` -> `event: my_event\ndata: payload\n\n`

Plain text and named event data accept LF, CRLF, and CR. Nex writes one
`data:` field per line, including empty and trailing lines. For example,
`send.("a\r\n\r\nb\n")` writes `data: a\ndata: \ndata: b\ndata: \n\n`.
The browser receives one event with `e.data` equal to `"a\n\nb\n"`.
An event name containing CR or LF raises `ArgumentError` before the event
is written. An uncaught error is logged and ends the stream.

Use `send.({:raw, bytes})` for already framed bytes. For compatibility,
top-level strings starting with exactly `"data: "` or `"event: "` (including
the space) also pass through unchanged. Supply your own terminating blank
line in these cases. To send arbitrary text literally, including either
prefix, use `send.(%{event: "message", data: text})`.

Use the native browser `EventSource` API on the client side:
```javascript
var es = new EventSource('/api/chat_stream');
var done = false;

es.onmessage = function(e) {
  document.getElementById('output').textContent += e.data;
};

es.addEventListener('done', function(e) {
  if (!done) { done = true; es.close(); }
});

es.onerror = function() {
  if (!done) { done = true; es.close(); }
};
```


## 4. Pros and Cons

*   **Pros**:
    *   **Extremely Simple**: Intuitive `send` callback pattern, automatic connection lifecycle management.
    *   **AI Friendly**: Perfect for streaming outputs from APIs like OpenAI or Anthropic.
    *   **Native Browser Support**: `EventSource` is supported in all modern browsers with no extra dependencies.
*   **Cons**:
    *   **Unidirectional**: Server-to-client only. For bidirectional needs, use LiveView or WebSockets.
    *   **Always close on `done`**: Always send a `done` event and close the `EventSource` in your client code to prevent reconnect loops.
    *   **Connection Limits**: HTTP/1.1 has concurrent connection limits. It is highly recommended to use HTTP/2 in production.
