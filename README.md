# Nex
 
 **File-based routing and LiveView for Elixir**
 
 Build interactive pages with `use Nex.Page` and serve HTML or JSON with `use Nex`.

 ## Why Nex
 
 Nex is built for developers who want to ship real products without dragging in SPA complexity or framework ceremony.
 
 - **LiveView** — handle browser events in Elixir and render updates with HEEx
 - **File-based routing** — routes come from the filesystem, not route config
 - **Fast iteration** — hot reloading, simple project structure, and low boilerplate
 - **AI-friendly locality** — UI and behavior live close together, which makes the codebase easier for both humans and agents to modify
 
 ## What Nex Is and Is Not
 
 Nex is a pragmatic framework for:
 
 - indie products
 - internal tools and dashboards
 - interactive web apps
 - JSON APIs and streaming endpoints
 - teams that want SSR with less complexity
 
 Nex is not trying to be:
 
 - a Phoenix replacement for every use case
 - a batteries-included enterprise platform
 - the best fit for complex SPAs
 
## Nex 0.5.1 (source checkout)

This checkout targets 0.5.1. The Hex quick start below may install a different version. See the [LiveView and HTTP migration notes](website/priv/docs/release_notes.md) before upgrading.

Pages default to SSR. See [Static rendering](website/priv/docs/static_rendering.md) for build-time HTML and request-driven regeneration.

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and handlers, write the route manifest to the app’s `ebin` directory, and generate static pages. Production reads the manifest first and falls back to source discovery when it is absent. Run `MIX_ENV=prod mix release` next to package a standalone OTP release.

## Quick Start

The LiveView examples target this checkout. If your installed package lacks `Nex.Page`, point the generated app’s `nex_core` dependency at the local `framework/` directory and run `mix deps.get`.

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
 - On plain SSR pages, use a public function such as `def create(req)` for a Page Action. Name the argument `req` or `_req`, or match `%Nex.Req{}` explicitly. Rename `def create(request)` or `def create(_)` before upgrading. Nex excludes ordinary functions such as `def helper(value)` from the action list. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, `head`, `render_mode`, and `paths` for the page lifecycle.
 - Optional `head(assigns)` returns HEEx for the document head.
 
 ### LiveView and native rendering

Use `Nex.Page` for interactive pages under `src/pages/`. Nex routes the file and supplies the LiveView endpoint and client scripts automatically. Keep deployment settings in `.env`.

- Return a map from `mount()` or `mount(req)`. Use `req.query` for path and query parameters.
- Write `def render()` with implicit HEEx assigns such as `{@count}`.
- Literal `phx-click`, `phx-change` and `phx-submit` names in the page template register events. For events emitted by external components, declare `events [:increment]` in the page module.
- Implement `increment(state)` or `add_todo(params, state)`. Return a map containing only changed keys. Nex merges the patch into page state and LiveView updates the rendered HTML. Event names never create HTTP routes.

Use `Nex` for native SSR, static generation, incremental static regeneration (ISR), components and APIs. Only plain SSR pages expose native HTTP form handlers.

 ### APIs and Realtime
 
 - Shared `Nex.Req` for HTTP page mounts, SSR form handlers, and APIs. Read path and query params from `req.query` and submitted data from `req.body`.
 - Shared response constructors and `Nex.Handler.Responder` for HTML, JSON, redirects, and streams
 - Native SSE streaming with `Nex.stream/1`
 - WebSocket support for user-defined handlers
 - Store and Session use local ETS by default. Set `state_node` to the same owner node name atom on every node to share state. Flash messages survive redirects until the first successful SSR page GET.
 
 ### Developer Experience

 - Low-boilerplate layouts and page modules
 - `AGENTS.md` bootstrap plus a project-local `SKILL.md` for AI assistants
 - `mix nex.check` validates routes and handler signatures. Use `--json` for machine-readable results.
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

Save this as `src/pages/index.ex` and open `/`. Each connected page has its own counter.

```elixir
defmodule MyApp.Pages.Index do
  use Nex.Page

  def mount(), do: %{count: 0}

  def render() do
    ~H"""
    <button phx-click="increment">Count: {@count}</button>
    """
  end

  def increment(state), do: %{count: state.count + 1}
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
