# Routing System

Nex's routing system follows the principle of "file-as-router," allowing you to organize your application URLs intuitively through directory structure.

## 1. Static Routes

The simplest form of routing is direct mapping.

*   `src/pages/index.ex` -> `/`
*   `src/pages/about.ex` -> `/about`
*   `src/pages/contact/index.ex` -> `/contact`
*   `src/pages/blog/list.ex` -> `/blog/list`

## 2. Dynamic Routes `[id]`

When you need to capture parameters in a URL, use the square bracket syntax for filenames.

*   `src/pages/users/[id].ex` -> `/users/123` (params: `id="123"`)
*   `src/pages/posts/[slug].ex` -> `/posts/hello-nex` (params: `slug="hello-nex"`)

Create `src/pages/users/[id].ex` in the counter project. Open `/users/123` to see the selected ID.

```elixir
defmodule Counter.Pages.Users.Id do
  use Nex.Page

  def mount(req), do: %{id: req.query["id"]}
  def render(), do: ~H"<h1>User {@id}</h1>"
end
```

## 3. Catch-All Routes `[...path]`

Both catch-all forms must be the final route segment. `[...path]` requires one or more segments. `[[...path]]` accepts zero or more.

*   `src/pages/docs/[...path].ex` -> `/docs/intro/getting-started` (params: `path=["intro", "getting-started"]`)

Use `src/pages/docs/[[...path]].ex` to serve `/docs` as well. Read captured segments from `req.query["path"]`.

## 4. Parameter Priority

Nex merges these values into `req.query` in priority order. Submitted values stay in `req.body`.

1.  **Path Parameters**: e.g., `id` in `/users/[id]`.
2.  **Query Parameters**: e.g., `q` in `/search?q=nex`.

Path segments are decoded once, so `%252F` becomes `%2F`. Repeated top-level query keys preserve order, so `?tag=a&tag=b` gives `req.query["tag"] == ["a", "b"]`.

## 5. Route Matching Rules

When a URL matches multiple possible route files, Nex sorts them by priority:

1.  Static segment such as `new`.
2.  Dynamic segment such as `[id]`.
3.  Catch-all segment such as `[...path]`.
4.  Optional catch-all segment such as `[[...path]]`.

Example: Visiting `/users/new`
*   If `src/pages/users/new.ex` exists, it will take priority over `src/pages/users/[id].ex`.

Dispatch uses the method and path segments returned by middleware unless it halts the request. HEAD uses GET without a response body. OPTIONS on a matched route defaults to 204 with an `Allow` header. APIs can override these defaults with `head/1` and `options/1`. Unsupported HTTP methods return 405.

The source projects for [Blog](/examples/blog) and [Notes](/examples/notes) use dynamic routes for Markdown posts and saved notes.

## 6. Native form handlers

These paths apply only to plain SSR pages. A LiveView event dispatches by name inside its connected page.

Append the action name to the concrete page path. For example, `POST /users/123/save` calls `MyApp.Pages.Users.Id.save(req)` with `req.query["id"] == "123"`.
