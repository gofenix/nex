# Rendering lifecycle

## Interactive pages

1. Nex resolves the file route and renders a `Nex.Page` as HTML. A request-aware mount receives the URL path and query in `Nex.Req`.
2. The built-in client connects to the LiveView endpoint. Mount runs again, so keep both mounts free of writes.
3. A registered browser event calls the corresponding Elixir function. The handler returns changed keys. LiveView renders the updated assigns and sends the difference to the browser.
4. A fresh page load starts a new lifecycle. Persist any data that needs to survive it.

See [LiveView pages](/docs/core_liveview_guide) for a counter and a form.

## Native rendering

A GET calls `mount(req)` and passes its map to `render(assigns)`. A response such as `Nex.status(404)` short-circuits rendering. The optional `_app.ex` wraps page content before `_document.ex` builds the document. Use `head(assigns)` for page metadata.

A native form submission invokes its named HTTP handler. Return `Nex.redirect("/tasks")` to load updated data on a new GET. For public content, see [static rendering and ISR](/docs/static_rendering).
