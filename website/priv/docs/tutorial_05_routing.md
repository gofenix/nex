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

Accessing parameters in code:
```elixir
defmodule MyApp.Pages.Users.Id do
  use Nex
  
  def mount(req) do
    case Accounts.find_user(req.query["id"]) do
      nil -> Nex.status(404)
      user -> %{user: user}
    end
  end
end
```

## 3. Catch-All Routes `[...path]`

If you need to capture all remaining path segments, use the `[...name]` syntax.

*   `src/pages/docs/[...path].ex` -> `/docs/intro/getting-started` (params: `path=["intro", "getting-started"]`)

Use `[[...path]].ex` for an optional catch-all. Read captured segments from `req.query["path"]`.

## 4. Parameter Priority

Nex merges these values into `req.query` in priority order. Submitted values stay in `req.body`.

1.  **Path Parameters**: e.g., `id` in `/users/[id]`.
2.  **Query Parameters**: e.g., `q` in `/search?q=nex`.

## 5. Route Matching Rules

When a URL matches multiple possible route files, Nex sorts them by priority:

1.  Static segment such as `new`.
2.  Dynamic segment such as `[id]`.
3.  Catch-all segment such as `[...path]`.
4.  Optional catch-all segment such as `[[...path]]`.

Example: Visiting `/users/new`
*   If `src/pages/users/new.ex` exists, it will take priority over `src/pages/users/[id].ex`.

## 6. Page Action Paths

Append the action name to the concrete page path. For example, `POST /users/123/save` calls `MyApp.Pages.Users.Id.save(req)` with `req.query["id"] == "123"`.
