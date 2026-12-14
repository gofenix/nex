# Architecture

## From URL to HTML

Bandit accepts the request. The Phoenix endpoint serves the LiveView client assets and socket. Other requests pass to `Nex.Router`, which routes public assets and passes application requests to the handler.

The handler loads request state and runs the middleware. A plug can halt a request or change the method and path. File routes determine the page or API module. Plain pages render HEEx or return an HTTP response. The shared app layout and document wrap page HTML.

## From button to event

A `Nex.Page` begins with an HTTP render. The browser connects to the LiveView socket and mounts again. LiveView associates the connected page with its own process. When an event arrives, Nex passes the current state and optional event parameters to its registered function. LiveView renders the changed values and sends the resulting diff.

Literal event bindings in the page template register handlers at compile time. For events emitted by another module, declare the names explicitly with `events [:save]`. A native `handle_event/3` takes over dispatch. See [LiveView pages](/docs/core_liveview_guide).

## From files to routes

Development discovers and caches file routes and invalidates them when source files change. A production [build](/docs/cli) validates handlers and writes a compiled route manifest. It also generates HTML for the public paths of static and revalidated pages.

## Where data lives

A LiveView process holds its own temporary state. Native HTTP page and session state use node-local ETS by default. Use a database for records that must survive restarts. See [scaling](/docs/scaling) for distributed deployments.
