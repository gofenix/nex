# Nex
 
 **The simplest way to build HTMX apps in Elixir**
 
 Nex is a minimalist, HTMX-first toolkit for building server-rendered Elixir apps fast.

 ## Why Nex
 
 Nex is built for developers who want to ship real products without dragging in SPA complexity or framework ceremony.
 
 - **HTMX-first** — server-rendered UX without a large frontend stack
 - **Minimal API surface** — one `use Nex` entry point for pages, APIs, and components
 - **File-based routing** — routes come from the filesystem, not route config
 - **Fast iteration** — hot reloading, simple project structure, and low boilerplate
 - **AI-friendly locality** — UI and behavior live close together, which makes the codebase easier for both humans and agents to modify
 
 ## What Nex Is and Is Not
 
 Nex is a pragmatic framework for:
 
 - indie products
 - internal tools and dashboards
 - HTMX-first web apps
 - JSON APIs and streaming endpoints
 - teams that want SSR with less complexity
 
 Nex is not trying to be:
 
 - a Phoenix replacement for every use case
 - a batteries-included enterprise platform
 - the best fit for complex SPAs
 
## Nex 0.5.1 (source checkout)

This checkout targets 0.5.1. The Hex quick start below may install a different version. See the [migration notes for 0.5.0 apps](website/priv/docs/release_notes.md) before upgrading.

Pages default to SSR. See [Static rendering](website/priv/docs/static_rendering.md) for build-time HTML and request-driven regeneration.

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and handlers, write the route manifest to the app’s `ebin` directory, and generate static pages. Production reads the manifest first and falls back to source discovery when it is absent. Run `MIX_ENV=prod mix release` next to package a standalone OTP release.

## Quick Start

```bash
mix archive.install hex nex_new
mix nex.new my_app
cd my_app
mix nex.dev
```

Then open `http://localhost:4000`.
This default scaffold is the `basic` starter: the lightest way to learn Nex.
Generated apps include `AGENTS.md` plus a project-local skill at `.agents/skills/nex-project/SKILL.md` for AI onboarding.

If you want the product starter with auth, database wiring, and a protected dashboard:

```bash
mix nex.new my_app --starter saas
```
 
 ## Example Project Structure
 
 ```
 my_app/
 ├── .agents/
 │   └── skills/
 │       └── nex-project/
 │           └── SKILL.md
 ├── AGENTS.md
 ├── src/
 │   ├── api/
 │   │   └── todos/
 │   │       └── index.ex
 │   ├── components/
 │   └── pages/
 │       ├── _app.ex
 │       ├── _document.ex
 │       ├── index.ex
 │       └── [id].ex
 ├── mix.exs
 └── Dockerfile
 ```
 
 ## Core Capabilities
 
 ### Pages and Routing
 
 - File-based routing from `src/pages/`
 - Dynamic segments like `[id]` and `[slug]`. Both catch-all forms must be the final route segment. `[...path]` requires one or more segments. `[[...path]]` accepts zero or more.
 - Use a public function such as `def create(req)` for a Page Action. Name the argument `req` or `_req`, or match `%Nex.Req{}` explicitly. Rename `def create(request)` or `def create(_)` before upgrading. Nex excludes ordinary functions such as `def helper(value)` from the action list. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, `head`, `render_mode`, and `paths` for the page lifecycle.
 - Optional `head(assigns)` returns HEEx for the document head.
 
 ### HTMX and SSR

- HTML-first rendering with HEEx templates
- HTMX integration out of the box (`Nex.HTMX` helpers for inspecting requests and controlling swaps, history, and events)
- CSRF protection for Page Actions. Local POST forms carry hidden `_csrf_token` and `_nex_page_id` fields.
- Use `<.link href="/docs">Docs</.link>` for HTMX navigation. Give a persistent element the same unique `id` and `hx-preserve` on both pages. Add `prefetch={true}` to opt into hover or focus prefetch for eligible local static or revalidating pages.
 
 ### APIs and Realtime
 
 - Shared `Nex.Req` for page mounts, actions, and APIs. Read path and query params from `req.query` and submitted data from `req.body`.
 - Shared response constructors and `Nex.Handler.Responder` for HTML, JSON, redirects, and streams
 - Native SSE streaming with `Nex.stream/1`
 - WebSocket support for user-defined handlers
 - Store and Session use local ETS by default. Set `state_node` to the same owner node name atom on every node to share state. Flash messages survive redirects until the first successful SSR page GET.
 
 ### Developer Experience

 - Unified `use Nex` entry point
 - Low-boilerplate layouts and page modules
 - `AGENTS.md` bootstrap plus a project-local `SKILL.md` for AI assistants
 - `mix nex.check` validates routes, HTMX targets, and handler signatures. Checks reject literal request arguments such as `def create("todo")` and missing files for literal `hx-get="/static/..."` targets under `priv/static/`. Use `--json` for machine-readable results.
 - `Nex.Test` exercises requests through `Nex.Router`.
 - Built-in static file serving
 - Example gallery and product-shaped apps in the same repository
 
 ## Configuration

 Keep deployment settings in `.env`. Set application-level Nex options with `Nex.Config.configure/1`, or pass them in `{Nex.Supervisor, opts}` when your application supervises Nex.

 ## Monorepo Map
 
 ### Main Product Line: Nex
 
 - `framework/` — the core Nex framework package `nex_core`
 - `installer/` — `mix nex.new` project generator
 - `nex_base/` — schema-less database layer and query builder
 - `examples/` — the Nex gallery, including focused patterns and larger app examples
 - `website/` — the official site built with Nex itself
 
 ## Start Here
 
If you want the fastest path into Nex, use this sequence:

1. Read this README
2. Start with `mix nex.new` for the default `basic` scaffold, or use `mix nex.new --starter saas` when you want the auth + database starter
3. Open one focused example
4. Open more of the gallery once the basics click
 
 ## Example Gallery

 Browse the gallery in [`examples/`](examples/). The canonical example metadata now lives in [`examples/catalog.exs`](examples/catalog.exs), which drives the website, CI matrix, and batch verification scripts.
 
 ## A Tiny Example
 
 ```elixir
 defmodule MyApp.Pages.Index do
   use Nex
 
   def mount(_req) do
     %{count: Nex.Store.get(:count, 0)}
   end
 
   def render(assigns) do
     ~H"""
     <div>
       <h1>Counter</h1>
       <div id="counter-display">{@count}</div>
       <button hx-post="/increment" hx-target="#counter-display" hx-swap="outerHTML">+</button>
     </div>
     """
   end
 
   def increment(_req) do
     count = Nex.Store.update(:count, 0, &(&1 + 1))
     assigns = %{count: count}

     ~H"""
     <div id="counter-display">{@count}</div>
     """
   end
 end
 ```
 
 ## Documentation and Packages
 
 - [Nex v0.5.1 Contract](NEX_CONTRACT.md)
 - [Official Documentation](https://nex-framework.up.railway.app/docs)
 - [Hex Package: nex_core](https://hex.pm/packages/nex_core)
 - [Hex Package: nex_new](https://hex.pm/packages/nex_new)
 - [HexDocs: nex_core](https://hexdocs.pm/nex_core)
 - [HexDocs: nex_new](https://hexdocs.pm/nex_new)
 
 ## Open Source
 
 If you want to contribute or evaluate the repository for adoption, start here:
 
 - [Contributing Guide](CONTRIBUTING.md)
 - [Security Policy](SECURITY.md)
 - [Code of Conduct](CODE_OF_CONDUCT.md)
 - [Versioning](VERSIONING.md)
 - [Changelog](CHANGELOG.md)
 
 ## License
 
 MIT
