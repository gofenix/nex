# Navigation

Use a normal link to load another file route. Nex resolves the next request from the URL. A fresh page starts its own state.

```heex
<nav>
  <a href="/">Home</a>
  <a href="/posts">All posts</a>
</nav>
```

## Keep a selection in the URL

The [Notes demo](/examples/notes) lets you try the editor in memory. In the full project at `examples/notes`, each note has an address such as `/notes/42`. The page reads `req.query["id"]` on mount. A saved note survives a reload because the editor reads it from SQLite.

When a click must wait for a preceding save, handle the click on the same LiveView connection and redirect after saving. The Notes example uses native `handle_event/3` for access to the socket.

```elixir
def handle_event("back", _, socket) do
  {:noreply, redirect(socket, to: "/")}
end
```

A native callback takes over event dispatch. Implement every event on that page. Nex mounts LiveViews outside Phoenix.Router, so router-dependent callbacks and helpers such as `handle_params/3` and `push_patch/2` are unavailable.

## Redirect after a browser POST

Return `Nex.redirect("/dashboard")` from a [plain HTTP handler](/docs/core_action_guide). This is useful after signing in or setting a cookie.

## Warm a public page

In a plain `use Nex` template, use `<.link href="/posts" prefetch={true}>Posts</.link>` for an eligible local static or revalidated page. Hover or keyboard focus can warm the server cache. Clicking still makes a fresh request. See [static rendering](/docs/static_rendering).
