# Architecture and Design Decisions

Nex is dedicated to providing an extremely efficient Web architecture suitable for AI-assisted development. Understanding its internal mechanisms will help you build more robust applications.

## 1. Request Processing Flow

A native HTTP request passes through these core components:

1.  **Bandit (Web Server)**: High-performance underlying Web server receives raw TCP/HTTP requests.
2.  **Nex.Router (Plug.Router)**: Parses basic paths, distinguishing between built-in endpoints (like hot reload) and business logic.
3.  **Nex.Handler (Core Dispatcher)**:
    *   **Context Preparation**: Prepares request state and runs middleware. Dispatch uses the rewritten method and path unless middleware halts.
    *   **Security Validation**: Automatically performs CSRF validation (for plain SSR form handlers).
    *   **Route Dispatch**: Dispatches to `Api` or `Pages` based on `RouteDiscovery` results.
    *   **State Association**: Reads the page ID from the hidden `_nex_page_id` form field and associates it with `Nex.Store`.
    *   **Result Conversion**: An assigns map from `mount/1` enters the page rendering pipeline. `Nex.Handler.Responder` handles `Nex.Response` and rendered HEEx results from the supported entry points.

## 2. Compile-Time Magic: `use Nex`

When you write `use Nex`, the framework performs the following behind the scenes:

*   **Auto-Import**: Imports HEEx and helpers from `Nex.CSRF` and `Nex.Helpers`. It aliases `Nex.Cookie`, `Nex.Session`, and `Nex.Flash` in pages, components, layouts, and APIs.
*   **Attribute Injection**: Automatically adds necessary metadata to the module to facilitate scanning by `RouteDiscovery`.
*   **Development Assistance**: In development environments, injects metadata required for hot reloading.

## 3. Route Discovery Mechanism (`RouteDiscovery`)

Nex does not use traditional route table files; instead, it adopts a **dynamic scanning + caching** mechanism:

*   **Scanning Rules**: Upon startup, it scans all `.ex` files under `src/pages` and `src/api`.
*   **Priority Algorithm**:
    Static segments are preferred over dynamic segments, then catch-all and optional catch-all segments.
*   **Hot Reload Support**: In development mode, file changes automatically trigger cache clearing, and the next request re-scans the file system, achieving second-level hot updates.

## 4. Core Design Decisions

### Why Choose ETS-Based Store?
*   **Performance**: Avoids database IO overhead, supporting extremely high-frequency real-time interactions.
*   **Concurrency**: Thanks to the BEAM concurrency model, each user's state is independent.
*   **Simplified Logic**: Developers don't need to manage session synchronization; just `get` and `put`.

### Why Share the Response Pipeline?
*   **Consistency**: Plain SSR form handlers and APIs share HTTP status, headers, redirects, and streaming behavior.
*   **DX (Developer Experience)**: Provides precise fix guidance upon errors, instead of having developers dig through source code.

### LiveView dispatch

Nex routes a `Nex.Page` file using the same filesystem conventions. The initial request renders HTML. The client connects to the framework endpoint and mounts the page again. Keep mount free of writes.

Nex registers literal event names in the page template at compile time. External components require an explicit declaration such as `events [:save]`. The connected process passes state and optional parameters to the handler, merges its map patch, and sends a rendered diff to the browser.
