# Static Rendering

Nex renders pages on each request by default. Keep that default for dashboards, search results, flash messages, and anything that depends on the visitor. For public content, choose a rendering mode in the page module.

| `render_mode/0` | When Nex renders the page |
| --- | --- |
| `:ssr` or omitted | Every request |
| `:static` | During `mix nex.build` |
| `{:revalidate, 60}` | During the build and on the first request after 60 seconds |

## Generate a public page

In `src/pages/about.ex`, opt in to static site generation (SSG).

```elixir
defmodule MyApp.Pages.About do
  use Nex

  def render_mode, do: :static
  def render(assigns), do: ~H"<h1>About us</h1>"
end
```

Run `MIX_ENV=prod mix nex.build` before `MIX_ENV=prod mix release`. Nex compiles the rendered HTML into an application module in `ebin`. The release serves those pages without the source directory. It still runs a Nex server to process requests and supply fresh form fields. In development or without a compiled static module, Nex renders the public preview on demand.

## Enumerate dynamic paths

For `src/pages/articles/[slug].ex`, list the public paths that should exist in this build.

```elixir
defmodule MyApp.Pages.Articles.Slug do
  use Nex

  def render_mode, do: {:revalidate, 300}
  def paths, do: [%{"slug" => "welcome"}, %{"slug" => "roadmap"}]
  def mount(req), do: %{slug: req.query["slug"]}
  def render(assigns), do: ~H"<h1>{@slug}</h1>"
end
```

This build serves `/articles/welcome` and `/articles/roadmap`. Other slugs return 404. Rebuild to change the list. Each map must have exactly the route's string keys and be unique. Use decoded, nonempty strings for single segments. For `[...path]`, supply a nonempty list such as `%{"path" => ["guides", "start"]}`. An optional `[[...path]]` also accepts `%{"path" => []}` for the parent URL. A path shadowed by another page fails the build.

## Regenerate public content

Incremental static regeneration (ISR) accepts a positive integer interval in seconds. The first request after expiry waits for a fresh render. Concurrent visitors receive the last successful version while it runs. If rendering raises or exceeds 30 seconds, Nex logs the failure, keeps the previous version, and retries on the next request. Each server node maintains its own regenerated HTML in memory. Restarting restores the build snapshot.

## Keep shared HTML public

Nex runs the page and layouts in a fresh process with an anonymous GET request. Only route parameters appear in `req.query`. The query string, cookies, request headers, and visitor session are unavailable. Return an assigns map from `mount/1`. Keep rendering and path enumeration free of side effects. Anything you load from a database or environment and include in the HTML becomes public.

Nex inserts a new page ID and CSRF token for each response and sends `Cache-Control: private, no-store`. Use the standard form helpers and keep these values intact. Do not generate a token manually or write session, cookie, or page state during rendering. Place HTTP form handlers on plain SSR pages. Use [LiveView](/docs/core_liveview_guide) for interactive state.
