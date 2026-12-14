# Building JSON APIs

Define API handlers in `src/api/`. Each file is routed under `/api`, such as `src/api/todos/index.ex` at `/api/todos` and `src/api/todos/[id].ex` at `/api/todos/42`.

Dispatch uses the method and path segments returned by middleware unless it halts the request. HEAD uses GET without a response body. OPTIONS on a matched route defaults to 204 with an `Allow` header. APIs can override these defaults with `head/1` and `options/1`. Unsupported HTTP methods return 405.

## Request Fields

Each HTTP handler receives `Nex.Req`, the same struct used by request-aware mounts and plain SSR form handlers.

| Field | Contents |
| :--- | :--- |
| `req.query` | Query string and path parameters. Path parameters take precedence. Repeated scalar query keys become ordered lists. |
| `req.body` | Parsed request body, which may be a map, a `Plug.Upload`, or `nil`. |
| `req.headers` | Map of lowercase header names to string values. |
| `req.cookies` | Read-only map of incoming cookies. Use `Nex.Cookie` to set cookies. |
| `req.method` | Uppercase HTTP method string. |
| `req.path` | Request path. |
| `req.private` | The underlying connection's private data. |

For cookie-authenticated writes, explicitly check [CSRF and permissions](/docs/authentication). LiveView mounts only receive the original URL path and query fields.

## Handler Examples

In `src/api/todos/[id].ex`:

```elixir
defmodule MyApp.Api.Todos.Id do
  use Nex

  def get(req) do
    Nex.json(%{id: req.query["id"], name: "Sample Todo"})
    |> Nex.header("cache-control", "no-store")
  end
end
```

In `src/api/todos/index.ex`:

```elixir
defmodule MyApp.Api.Todos.Index do
  use Nex

  def post(req) do
    case req.body do
      %{"title" => title} when is_binary(title) and title != "" ->
        case NexBase.from("todos") |> NexBase.insert(%{title: title}) |> NexBase.select() |> NexBase.run() do
          {:ok, [todo]} -> Nex.json(todo, status: 201)
          {:error, _reason} -> Nex.json(%{error: "Could not save todo"}, status: 422)
        end

      _ ->
        Nex.json(%{error: "Title is required"}, status: 400)
    end
  end
end
```

## Responses

API handlers and plain SSR form handlers return `Nex.Response` or rendered HEEx. Both go through `Nex.Handler.Responder`. Use `Nex.json/2` for JSON, `Nex.text/2` for plain text, `Nex.html/2` or HEEx for HTML, and `Nex.empty(status: 204)` for a no-content API response. Use `Nex.status/2` and `Nex.header/3` to adjust the HTTP response. Use `Nex.redirect/2` for HTTP redirects.

`Nex.json("ok")` sends the JSON string `"ok"`, including the quotes. Use `Nex.raw_json/2` only for pre-encoded JSON, for example `Nex.raw_json(Jason.encode!(todo))`.

Use `Nex.Test` to exercise handlers through `Nex.Router`. For example, `get("/api/todos/42") |> assert_status(200) |> assert_json()` returns the decoded body for further assertions.

See the [Nex framework contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) for the full response and routing rules.
