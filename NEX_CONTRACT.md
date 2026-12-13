# Nex Framework Contract (v0.5.1)

This document is the single source of truth for Nex's core invariants.
Framework code, `mix nex.check`, `Nex.Test`, `mix nex.new` templates, `AGENTS.md`, and `.agents/skills/nex-project/SKILL.md` must conform to this contract with zero exceptions.

---

## 1. Request Contract (`Nex.Req`)

Every request entry point in Nex receives a `%Nex.Req{}` struct:

- **Page mount**: `def mount(req)` (or `def mount(_req)`)
- **Page action**: `def action_name(req)` (or `def action_name(_req)`)
- **API handler**: `def get(req)`, `def post(req)`, `def put(req)`, `def patch(req)`, `def delete(req)`

### Fields

| Field | Semantics |
| :--- | :--- |
| `req.query` | Map of query string params merged with dynamic path params (path params win). **Never contains body params.** |
| `req.body` | Parsed request body (`map()`, `%Plug.Upload{}`, or `nil` when no body is present). **Never merged into `req.query`.** |
| `req.headers` | Map of lowercased header names to string values. |
| `req.cookies` | Read-only map of incoming request cookies. Use `Nex.Cookie` to mutate cookies. |
| `req.method` | Uppercase HTTP method string (`"GET"`, `"POST"`, etc.). |
| `req.path` | Raw request path string (e.g. `"/users/42"`). |
| `req.private` | Underlying `conn.private` map. |

Path segments are decoded once, so `%252F` becomes `%2F`. Repeated top-level query keys preserve order, so `?tag=a&tag=b` gives `req.query["tag"] == ["a", "b"]`.

### HTMX Request Inspection (`Nex.HTMX`)

- `Nex.HTMX.request?(req)` — `true` when `HX-Request` header is present and not `"false"`.
- `Nex.HTMX.boosted?(req)` — `true` when `HX-Boosted` header is `"true"`.
- `Nex.HTMX.target(req)` — value of `HX-Target` header or `nil`.
- `Nex.HTMX.trigger_name(req)` — value of `HX-Trigger-Name` header or `nil`.
- `Nex.HTMX.trigger_id(req)` — value of `HX-Trigger` header or `nil`.
- `Nex.HTMX.current_url(req)` — value of `HX-Current-URL` header or `nil`.

---

## 2. Response Contract (`Nex.Response` & Single Responder Pipeline)

Pages, Page Actions, and API Handlers share one unified response pipeline (`Nex.Handler.Responder`).

### Constructors & Pipe Helpers (`Nex`)

All response constructors return `%Nex.Response{}`:

- `Nex.html(content, opts \\ [])` — accepts binary string or `%Phoenix.LiveView.Rendered{}` (`~H"..."`).
- `Nex.json(data, opts \\ [])` — JSON-encodes every value, including strings, with `application/json`.
- `Nex.raw_json(encoded, opts \\ [])` — sends pre-encoded JSON bytes unchanged.
- `Nex.text(text, opts \\ [])` — plain text with `text/plain`.
- `Nex.empty(opts \\ [])` — empty `text/html` body (`""`) with status `200` by default (so HTMX swaps clear targets cleanly; pass `status: 204` for no-content APIs).
- `Nex.redirect(to, opts \\ [])` — HTMX-aware everywhere:
  - When `HX-Request` is present: HTTP `200` with `hx-redirect: to`.
  - Otherwise: HTTP `status` (default `302`) with `location: to`.
- `Nex.refresh(opts \\ [])` — HTMX-aware everywhere:
  - When `HX-Request` is present: HTTP `200` with `hx-refresh: "true"`.
  - Otherwise: HTTP `302` with `location` set to `opts[:to]` or current request path (`"/"` fallback).
- `Nex.status(code, body \\ "")` / `Nex.status(%Nex.Response{}, code)` — constructs or updates status code.
- `Nex.header(%Nex.Response{}, key, value)` — sets a response header (lowercased key).
- `Nex.stream(callback)` — Server-Sent Events (`text/event-stream`) stream formatted identically across Page Actions and API Handlers.

### HTMX Response Helpers (`Nex.HTMX`)

Pipe-friendly helpers accepting either `%Nex.Response{}`, `%Phoenix.LiveView.Rendered{}` (`~H"..."`), or HTML binary, returning `%Nex.Response{}`:

- `push_url(resp, url)`
- `replace_url(resp, url)`
- `trigger(resp, event, detail \\ nil)`
- `trigger_after_swap(resp, event, detail \\ nil)`
- `trigger_after_settle(resp, event, detail \\ nil)`
- `retarget(resp, selector)`
- `reswap(resp, swap_style)`

### Allowed Return Values

- **`mount(req)`**:
  - Plain map `%{...}` (not a struct) → renders `render(assigns)` wrapped in `_app.ex` and `_document.ex`.
  - `%Nex.Response{}` → handled by `Nex.Handler.Responder` (e.g. `Nex.redirect("/login")`, `Nex.status(404)`). When status is `>= 400` and body is `""`, renders the standard error page for that status.
- **Page Action `create(req)` and API Handler `get/post/put/patch/delete(req)`**:
  - `%Nex.Response{}` → handled by `Nex.Handler.Responder`.
  - `%Phoenix.LiveView.Rendered{}` (`~H"..."`) → treated identically to `Nex.html(heex)`.

### Removed Legacy Patterns (Disallowed in v0.5+)

- No `Nex.Res` module.
- No `{:redirect, _}`, `{:refresh, _}`, `:not_found`, or `:empty` magic returns.
- No `Nex.Datastar`.

---

## 3. Routing & Explicit Action Addressing

Routes are discovered strictly from the filesystem:

- `src/pages/**/*.ex` → `GET` page routes and `POST`/`PUT`/`PATCH`/`DELETE` page actions.
- `src/api/**/*.ex` → HTTP method handlers (`get/1`, `post/1`, `put/1`, `patch/1`, `delete/1`) under `/api/*`, and WebSocket handlers under `/ws/*`.
- `src/components/**/*.ex` → reusable components (not routed).

Dispatch uses the method and path segments returned by middleware unless it halts the request. HEAD uses GET without a response body. OPTIONS on a matched route defaults to 204 with an `Allow` header. APIs can override these defaults with `head/1` and `options/1`. Unsupported HTTP methods return 405.

### Precedence

Segment priority from highest to lowest:
`static` > `[dynamic]` > `[...catchall]` > `[[...optional_catchall]]`.

Both catch-all forms must be the final route segment. `[...path]` requires one or more segments. `[[...path]]` accepts zero or more.

### Explicit Action Paths

Use a public function such as `def create(req)` for a Page Action. Name the argument `req` or `_req`, or match `%Nex.Req{}` explicitly. Rename `def create(request)` or `def create(_)` before upgrading. Nex excludes ordinary functions such as `def helper(value)` from the action list. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, `head`, `render_mode`, and `paths` for the page lifecycle.

To keep the name `request`, write `def create(%Nex.Req{} = request)`. An alias such as `alias Nex.Req, as: Request` works too. A bare `%Req{}` requires an alias to `Nex.Req`. The checker warns when a public function looks like an unregistered action. Rename the argument or make the helper private.

The checker considers all clauses together. Page actions must cover POST, PUT, PATCH and DELETE with registered signatures. A page's `mount/1` must accept GET and HEAD. API `get/1` must also cover HEAD unless the API defines `head/1`. Use an assigns map for `render/1`.

Static checks recognize literal methods, common type guards and explicit aliases. The signature analysis does not execute application code or expand user macros. If a guard cannot be verified and no compatible fallback covers the same method, `mix nex.check` and `mix nex.build` emit an `unverified_guard` warning. The route remains available. Unknown guards and request-dependent patterns can still fail at runtime. Exercise those branches with `Nex.Test` and representative requests.

Action paths are resolved from the effective request path — **never rewritten by client JS and never guessed from `Referer`**:

- Single segment `POST /create` → `Pages.Index.create/1`
- Multi segment `POST /todos/create` → `Pages.Todos.Index.create/1` (or `Pages.Todos.create/1`)
- Dynamic segment `POST /users/42/save` → `Pages.Users.Id.save/1` with `req.query["id"] == "42"`

HTMX requests, standard HTML `<form>` submissions, `curl`, and `Nex.Test` therefore behave identically.

---

## 4. Layout & Frontend Protocol

### Rendering and navigation

Pages default to request-time rendering (`:ssr`). For public content, use `def render_mode, do: :static` or `def render_mode, do: {:revalidate, 60}` to allow regeneration after 60 seconds. Dynamic routes in either mode require `paths/0` to return a list of unique maps with string keys matching the route parameters, for example `def paths, do: [%{"slug" => "intro"}]` for `[slug].ex`. Use lists of strings for catch-all values. Unlisted paths return 404.

The interval in `{:revalidate, seconds}` must be a positive integer. The next request after expiry triggers regeneration on that node. Keep personalized content, including flash messages, on SSR pages. See [Static rendering](website/priv/docs/static_rendering.md).

Use `<.link href="/docs">Docs</.link>` for HTMX navigation. Give a persistent element the same unique `id` and `hx-preserve` on both pages. Add `prefetch={true}` to warm a public static or ISR page on hover or keyboard focus. Root-relative, same-origin links without a query or fragment qualify. The credential-free GET follows no redirects and prepares the HTML on the serving node. Overlapping requests share a fetch, and later attempts can retry failures or refresh expired entries. Clicking still sends a normal HTMX GET through middleware, checks ISR freshness and receives full HTML with a fresh page ID and CSRF token.

### Layouts

- **HTMX** is the sole official first-class frontend protocol.
- Page shell uses two-phase convention layouts:
  - `src/pages/_app.ex` (`MyApp.Pages.App`) — optional app chrome wrapper receiving page assigns + `@inner_content`. Pages may opt out with `def layout, do: :none` or specify a custom module.
  - `src/pages/_document.ex` (`MyApp.Pages.Document`) — optional HTML document shell.
  - Optional page `head(assigns)` returns HEEx for the document head. A page title replaces the document title.
  - Legacy `MyApp.Layouts` is removed.
- `use Nex` imports HEEx (`~H`, `render_slot`), `raw/1`, `Nex.CSRF`, `Nex.Helpers`, `Nex.HTMX`, and aliases `Nex.Cookie`, `Nex.Session`, `Nex.Flash` consistently across Pages, Components, Layouts, and APIs (APIs may return JSON or HTMX HTML partials with `~H`).

---

## 5. State & Configuration

### State Boundaries

Store and Session use node-local ETS by default. For a single ETS owner, configure every connected node, including the owner, with the same node name atom, for example `Nex.Config.configure(state_node: :"state@host")`. Restarting the owner loses the data. For replicated state, include `:mnesia` in the host application's `extra_applications`, provision a shared disk schema and a majority-enabled table on at least three nodes, then set `state_node: :mnesia` on each server. Follow the [replicated state setup guide](website/priv/docs/replicated_state.md) before switching. Existing ETS data does not migrate automatically.

- `Nex.Store` uses `X-Nex-Page-Id` or the hidden `_nex_page_id` field in ordinary local POST forms. A full refresh creates a new page ID. The previous state entry remains until expiry or explicit cleanup. Keep `Nex.Store.update/3` callbacks pure because concurrent writes can cause retries.
- `Nex.Session` — a signed cookie identifies server-side session state across navigations.
- Flash messages survive redirects. Read them with `Nex.Flash.get/1` or `Nex.Flash.peek_all/0` during rendering. Nex takes a snapshot before rendering an SSR page GET. A successful HTTP 200 HTML response clears only the message versions present in that snapshot, even if unread. New or replaced messages survive, including concurrent writes. Static pages and prefetch requests leave messages intact. Use `Nex.Flash.pop_all/0` to atomically consume all live messages.
- `Nex.Cookie` — HTTP cookies persisted to response headers.
- `NexBase` — persistent SQL database (SQLite / PostgreSQL).

### Configuration Boundary

- **Runtime secrets & deployment settings** (`PORT`, `HOST`, `DATABASE_URL`, `SECRET_KEY_BASE`, etc.): `.env` via `Nex.Env` (never `config/*.exs`).
- **Application-level framework options** (`plugs`, `rate_limit`, `error_page_module`, `app_module`, `src_path`, `priv_dir`, `state_node`): passed explicitly to `Nex.Supervisor.start_link(opts)` (or `Nex.Config.configure/1`), keeping all framework configuration in one place.

---

## 6. Verification Guardrails

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and handlers, write the route manifest to the app’s `ebin` directory, and generate static pages. Rebuild with `MIX_ENV=prod mix nex.build` after upgrading or changing routes, actions, or API methods. Older manifests lack the handler lists used for dispatch. Production reads the manifest first and falls back to source discovery when it is absent. Run `MIX_ENV=prod mix release` next to package a standalone OTP release.

Mix can print dependency compilation messages to stdout before the task runs. For scripts, compile separately in the same environment, then capture each JSON document independently. Check the exit status of each command and keep stderr separate.

```sh
mix compile >&2
mix do loadpaths --no-compile + nex.check --json > check.json
mix do loadpaths --no-compile + nex.routes --json > routes.json
```

- `mix nex.check [--json]` validates discovered routes, HEEx `hx-*` targets, and handler signatures statically. Checks reject literal request arguments such as `def create("todo")` and missing files for literal `hx-get="/static/..."` targets under `priv/static/`.
- `Nex.Test` executes requests through `Nex.Router` with first-class HTMX/CSRF/session assertions.
