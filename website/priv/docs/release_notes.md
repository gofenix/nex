# Nex Release Notes

## Migrating from HTMX to LiveView

The Hex 0.5.1 generator creates HTMX apps. Follow [installation](/docs/getting_started) to compare your app with a new Git starter. Change the `nex_core` dependency in your app's `mix.exs` to the following entry.

```elixir
{:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}
```

Run `mix deps.get` and commit `mix.lock` with the migration. Reinstalling the generator alone leaves existing projects unchanged.

1. Remove the HTMX script, request headers, response helpers and swap listeners. Use standard links for document navigation.
2. Keep native SSR, static pages, ISR and APIs on `use Nex`. Keep ordinary HTTP form handlers on plain SSR pages only.
3. For interactive pages, switch to `use Nex.Page`. Initialize a map in `mount()` or `mount(req)` and write `def render()` with implicit HEEx assigns. Keep writes out of mount because it runs again on connection.
4. Replace action URLs with literal `phx-click`, `phx-change` or `phx-submit` names. Register events from external components using `events [:name]`. Replace HTML fragments with map patches from `increment(state)` or `add_todo(params, state)`.
5. Remove custom client setup. Nex supplies the endpoint and scripts automatically. Rebuild the manifest and test the [counter and form](/docs/core_liveview_guide) over a connected browser session.

## HTTP changes in 0.5.1

### Migrating from 0.5.0

1. Audit public one-argument page functions. Use a public function such as `def create(req)` for a Page Action. Name the argument `req` or `_req`, or match `%Nex.Req{}` explicitly. Rename `def create(request)` or `def create(_)` before upgrading. Nex excludes ordinary functions such as `def helper(value)` from the action list. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, `head`, `render_mode`, and `paths` for the page lifecycle.
2. Check routes that also serve a base path such as `/docs`. Rename `[...path].ex` to `[[...path]].ex` for that case. Both catch-all forms must be the final route segment. `[...path]` requires one or more segments. `[[...path]]` accepts zero or more.
3. Remove extra path decoding and check callers that expect a single query value. Path segments are decoded once, so `%252F` becomes `%2F`. Repeated top-level query keys preserve order, so `?tag=a&tag=b` gives `req.query["tag"] == ["a", "b"]`.
4. Pass Elixir values directly to `Nex.json/1`, which now encodes strings too. Switch pre-encoded payloads to `Nex.raw_json/1`.
5. Move side effects outside `Nex.Store.update/3` callbacks, which may run more than once. Store and Session use node-local ETS by default. To share state, configure every connected node, including the owner, with the same node name atom, for example `Nex.Config.configure(state_node: :"state@host")`. Restarting the owner loses the data. A refresh changes the page ID without deleting the old entry immediately. Local POST forms carry `_nex_page_id` automatically.
6. Flash messages survive redirects. Read them with `Nex.Flash.get/1` or `Nex.Flash.peek_all/0` during rendering. Nex clears them after the first successful SSR page GET (HTTP 200 HTML), even if unread. Static pages and prefetch requests leave them intact. Use `Nex.Flash.pop_all/0` to consume them earlier.
7. Run `mix nex.check` and your request tests. Checks reject literal request arguments such as `def create("todo")`. `Nex.Test` now runs through `Nex.Router`. Dispatch uses the method and path segments returned by middleware unless it halts the request. HEAD uses GET without a response body. OPTIONS on a matched route defaults to 204 with an `Allow` header. APIs can override these defaults with `head/1` and `options/1`. Unsupported HTTP methods return 405.

### Rendering and navigation

Pages default to request-time rendering (`:ssr`). For public content, use `def render_mode, do: :static` or `def render_mode, do: {:revalidate, 60}` to allow regeneration after 60 seconds. Dynamic routes in either mode require `paths/0` to return a list of unique maps with string keys matching the route parameters, for example `def paths, do: [%{"slug" => "intro"}]` for `[slug].ex`. See [Static rendering](/docs/static_rendering).


Pages can return HEEx from `head(assigns)` to add metadata or override the document title.

### Build and deployment

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and handlers, write the route manifest to the app’s `ebin` directory, and generate static pages. Rebuild with `MIX_ENV=prod mix nex.build` after upgrading or changing routes, actions, or API methods. Older manifests lack the handler lists used for dispatch. Production reads the manifest first and falls back to source discovery when it is absent. Run `MIX_ENV=prod mix release` next to package a standalone OTP release. Generated apps start `Nex.Server` under supervision in the release. For an existing app, add `{Nex.Server, app_module: MyApp}` to the release supervision tree and leave the listener to Mix during development.

Mix can print dependency compilation messages to stdout before the task runs. For scripts, compile separately in the same environment, then capture each JSON document independently. Check the exit status of each command and keep stderr separate.

```sh
mix compile >&2
mix do loadpaths --no-compile + nex.check --json > check.json
mix do loadpaths --no-compile + nex.routes --json > routes.json
```

## [0.4.0] - 2026-03-11

### Features
*   **Validator (`Nex.Validator`)**: Checks required fields, value types, formats and custom rules. See [validation](/docs/core_validation_guide) for the current return values.
*   **File Uploads (`Nex.Upload`)**: Built-in support for `multipart/form-data` uploads. Access files from `req.body`, validate them (size, type, extensions), and save them securely with built-in path-traversal protection.
*   **Custom Error Pages**: You can now define a custom error module (e.g., `MyApp.ErrorPages`) in your configuration to completely customize the HTML returned for 404, 500, and other error statuses.

### Fixes & Improvements
*   Installer command injection and argument parsing fixes.
*   Fixed a memory leak in the Rate Limiter by adding periodic ETS entry cleanup.
*   Various bug fixes and DX enhancements for CSRF and Session modules.

---

## [0.3.8] - 2026-02-20

### Features
*   **WebSockets (`Nex.WebSocket`)**: User-level WebSocket support with easy routing via `src/api/*`.
*   **Rate Limiting (`Nex.RateLimit`)**: Built-in ETS-based sliding window rate limiter, available as a direct API or a Plug middleware.

---

## [0.3.7] - 2026-02-20

### Features
*   **Cookie Management (`Nex.Cookie`)**: Read and write cookies directly in your actions.
*   **Session Storage (`Nex.Session`)**: Server-side session storage backed by ETS and signed cookies.
*   **Flash Messages (`Nex.Flash`)**: Session messages for redirects.
*   **Middleware (`Nex.Middleware`)**: Define your own Plug pipelines (e.g., for authentication) that run before the framework's router.

---

## [0.3.6] - 2026-02-20

### Features
*   **Static Asset Serving**: Automatically serve files from `priv/static/` via `/static/*`.
*   **Template Helpers**: Truncate, pluralize, clsx logic directly within `.ex` views.
*   **Better Errors**: An improved dark-themed error page for development showing exceptions and request details.

---

## [0.3.0] - 2025-12-31

### Features
*   **Unified Interface**: Introduced a single `use Nex` to replace multiple specific `use` macros.
*   **SSE Support**: Introduced `Nex.stream/1` for easy Server-Sent Events generation.
*   **API Improvements**: Re-designed `req` struct to align with modern web framework standards (Next.js).
