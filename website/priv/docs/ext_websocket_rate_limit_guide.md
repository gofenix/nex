# WebSockets & Rate Limiting

Nex provides built-in support for WebSockets and Rate Limiting to help you build real-time, resilient applications.

## WebSockets (Nex.WebSocket)

Nex supports user-level WebSockets via the `Nex.WebSocket` module. You can define a WebSocket handler in `src/api/` and it will automatically be mounted at `/ws/*`.

### Defining a Handler

Create a file like `src/api/chat.ex`:

```elixir
defmodule MyApp.Api.Chat do
  use Nex.WebSocket

  # Optional: Initial state when connection is upgraded
  def initial_state(req) do
    %{room: req.path}
  end

  # Called when a client connects
  def handle_connect(state) do
    # Subscribe to a pubsub topic
    Nex.WebSocket.subscribe("chat_room:general")
    {:ok, state}
  end

  # Called when a message is received from the client
  def handle_message(message, state) do
    # Broadcast to all subscribers
    Nex.WebSocket.broadcast("chat_room:general", "#{state.room}: #{message}")
    {:ok, state}
  end

  # Called when the client disconnects
  def handle_disconnect(state) do
    {:ok, state}
  end
end
```

### Client-Side Connection

Connect from the browser:

```javascript
const ws = new WebSocket("ws://localhost:4000/ws/chat");
ws.onmessage = (event) => console.log("Received:", event.data);
ws.onopen = () => ws.send("Hello world!");
```

## Rate Limiting (Nex.RateLimit)

Nex counts requests in fixed windows on each node. A 60-second window starts at each Unix minute boundary, so requests one second apart can use different quotas. Rejected attempts also increment the counter.

A supervised ETS owner keeps counters alive after requests exit. Restarting the owner or the `:nex_core` application resets all quotas on that node. Use a separate service if you need a cluster-wide or rolling limit.

### Configuration

Pass `rate_limit: [max: 100, window: 60]` to `{Nex.Supervisor, opts}` when supervising Nex directly, or set it at application startup:

```elixir
Nex.Config.configure(rate_limit: [max: 100, window: 60])
# Allows 100 requests per 60 seconds per IP
```

### Using Rate Limiting as Middleware

The easiest way to use the rate limiter is by adding `Nex.RateLimit.Plug` to your middleware pipeline:

```elixir
Nex.Config.configure(plugs: [Nex.RateLimit.Plug, MyApp.Plugs.Auth])
```

When the limit is exceeded, the plug automatically halts the request and returns an HTTP 429 status with `X-RateLimit-Limit` and `X-RateLimit-Remaining` headers.

### Manual Rate Limiting

You can also limit attempts by an application key, such as the submitted account email. In this example, `authenticate/1` is your application function and returns a `Nex.Response`.

```elixir
def login(req) do
  case req.body do
    %{"email" => email} when is_binary(email) and email != "" ->
      case Nex.RateLimit.check({:login_attempt, email}, max: 5, window: 900) do
        :ok -> authenticate(req.body)
        {:error, :rate_limited} -> Nex.status(429, "Too many login attempts")
      end

    _ ->
      Nex.status(400, "Email is required")
  end
end
```
