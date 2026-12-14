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
 - Dynamic segments like `[id]`, `[slug]`, and `[...path]`
 - Convention-over-configuration module structure
 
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
 - Shared request-time helpers for cookies, session, and flash
 
 ### Developer Experience

 - Low-boilerplate layouts and page modules
 - `AGENTS.md` bootstrap plus a project-local `SKILL.md` for AI assistants
 - `mix nex.check` validates routes and handler signatures. Use `--json` for machine-readable results.
 - `Nex.Test` exercises requests through the real handler pipeline.
 - Built-in static file serving
 - Six runnable examples, from page state to a SaaS dashboard
 
 ## Configuration

 Keep deployment settings in `.env`. Set application-level Nex options with `Nex.Config.configure/1`, or pass them in `{Nex.Supervisor, opts}` when your application supervises Nex.

 ## Monorepo Map
 
 ### Main Product Line: Nex
 
 - `framework/` — the core Nex framework published as `nex_core`
 - `installer/` — `mix nex.new` project generator
 - `nex_base/` — schema-less database layer and query builder
 - `examples/` — six self-contained lessons using local packages
 - `website/` — the official site built with Nex itself
 
## Learn Nex by building

Start with [Counter](https://github.com/gofenix/nex/tree/main/examples/counter/) for page state, then try Todos for forms, Blog for Markdown routes and JSON, Notes for SQLite autosave, Chat for PubSub, and Dashboard for the SaaS starter.

From the repository root, run any of the [six examples](https://github.com/gofenix/nex/tree/main/examples/) without external services.

```sh
cd examples/counter
mix deps.get
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). For a larger application, explore [Best of Elixir](https://github.com/gofenix/nex/tree/main/showcase/bestof_ex/).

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
 
 - [Nex v0.5 Contract](NEX_CONTRACT.md)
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
