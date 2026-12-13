# Page Action Routing

Use a public function such as `def create(req)` for a Page Action. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, and `head` for the page lifecycle. The part of the URL before the final segment selects the page. The final segment names the Action.

| Request | Page file | Action |
| :--- | :--- | :--- |
| POST /increment | src/pages/index.ex | increment/1 |
| POST /todos/create | src/pages/todos/index.ex | create/1 |
| PATCH /users/42/save | src/pages/users/[id].ex | save/1 |

Use the full action path in every HTMX attribute and HTML form. For example, write `hx-post="/todos/create"` on the todos page. The server resolves HTMX, HTML forms, and test requests from the method and URL path.

## Read the request

Actions receive the same `Nex.Req` struct as page mounts and API handlers. Read path and query parameters from `req.query`. Read submitted fields from `req.body`, which can be `nil` when no body was sent.

```elixir
def save(req) do
  id = req.query["id"]
  name = req.body["name"]
  # Save the new name for this user.
  Nex.json(%{id: id, name: name})
end
```

Path parameters take precedence over query string parameters with the same name. Nex validates CSRF tokens on page writes and includes the current page ID in HTMX requests so Actions can read and update that page's `Nex.Store` state.

## Return a response

Actions and API handlers return a `Nex.Response` or rendered HEEx. Both go through `Nex.Handler.Responder`.

| Return value | Effect |
| :--- | :--- |
| Rendered HEEx or Nex.html(content) | Send HTML for an HTMX swap. |
| `Nex.empty()` | Send HTTP 200 with an empty HTML body. Use an outer swap to remove a target or hx-swap="none" to preserve the DOM. |
| `Nex.redirect(to, opts)` | Send HX-Redirect and HTTP 200 to HTMX, or an HTTP redirect with Location to other clients. |
| `Nex.refresh(opts)` | Send HX-Refresh and HTTP 200 to HTMX, or HTTP 302 to opts[:to] or the request path to other clients. |
| `Nex.status(code, body)` | Set a status and optional body. Pipe an existing response into Nex.status(code) to change its status. |
| `Nex.header(response, key, value)` | Set a response header. |
| `Nex.stream(callback)` | Send a Server-Sent Events stream. |

See the [Nex v0.5.1 Contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) for the complete request and response rules.
