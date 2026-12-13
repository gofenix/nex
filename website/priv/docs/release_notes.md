# Nex Release Notes

## 0.5.1 (unreleased)

### Migrating from 0.5.0

1. Audit public one-argument page functions. Use a public function such as `def create(req)` for a Page Action. There is no action macro. Keep helpers private with `defp`. Nex reserves `mount`, `render`, `layout`, and `head` for the page lifecycle.
2. Check routes that also serve a base path such as `/docs`. Rename `[...path].ex` to `[[...path]].ex` for that case. Both catch-all forms must be the final route segment. `[...path]` requires one or more segments. `[[...path]]` accepts zero or more.
3. Remove extra path decoding and check callers that expect a single query value. Path segments are decoded once, so `%252F` becomes `%2F`. Repeated top-level query keys preserve order, so `?tag=a&tag=b` gives `req.query["tag"] == ["a", "b"]`.
4. Pass Elixir values directly to `Nex.json/1`, which now encodes strings too. Switch pre-encoded payloads to `Nex.raw_json/1`.
5. Move side effects outside `Nex.Store.update/3` callbacks, which may run more than once. Store and Session use node-local ETS. A refresh changes the page ID without deleting the old entry immediately. Local POST forms carry `_nex_page_id` automatically.
6. Flash messages persist across redirects in the session. `Nex.Flash.get/1` and `Nex.Flash.peek_all/0` leave them intact. Call `Nex.Flash.pop_all/0` to read and clear all messages.
7. Run `mix nex.check` and your request tests. `Nex.Test` now runs through `Nex.Router`. Dispatch uses the method and path segments returned by middleware unless it halts the request. HEAD uses GET without a response body. OPTIONS on a matched route defaults to 204 with an `Allow` header. APIs can override these defaults with `head/1` and `options/1`. Unsupported HTTP methods return 405.

Pages can return HEEx from `head(assigns)` to add metadata or override the document title.

### Build and deployment

Inspect routes with `mix nex.routes` or `mix nex.routes --json`. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and request contracts, and write a route manifest to the app’s `ebin` directory. Nex 0.5.1 supports request-time rendering. The build does not generate static pages (SSG), perform incremental regeneration (ISR), or automatically package a standalone release.

## [0.4.0] - 2026-03-11

### Features
*   **Validator (`Nex.Validator`)**: Powerful data validation module to sanitize and validate incoming request parameters. Supports required fields, type casting (string, integer, float, boolean), custom regex formatting, and custom validation functions.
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
