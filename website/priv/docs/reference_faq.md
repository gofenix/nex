# Frequently asked questions

## Why is Nex.Page unavailable?

The older Hex 0.5.1 framework uses HTMX. Check the `nex_core` dependency in `mix.exs`. For a new project, follow the [Git installation instructions](/docs/getting_started). For an existing project, review the [migration guide](/docs/release_notes).

## Why is my new page missing?

Check that its filename ends in `.ex` and its module matches the application and route. Run `mix nex.check` and `mix nex.routes`. Static names win over dynamic segments, so `users/new.ex` takes precedence over `users/[id].ex`. Production deployments need a fresh build after a route change.

## Why does the page load but clicks do nothing?

HTML can arrive before the WebSocket connects. Check that the page uses `Nex.Page`, the scripts under `/nex/` load and `/nex/live/websocket` upgrades successfully. Check the [proxy configuration](/docs/tutorial_06_deployment) if it only fails in production.

Match each literal event to a handler. Declare `events [:increment]` for an event emitted by another module. A native `handle_event/3` takes over all event dispatch for its page.

## Why does mount run twice?

The HTTP request renders the initial document. LiveView mounts again on connection and may repeat that work after reconnecting. Keep database writes in event handlers. Subscribe to real-time updates only on a connected socket.

## Why did my form or cart reset?

Each LiveView has temporary state. Use `phx-change` and a bound input value for a draft. A full page load starts fresh. Save important records to a database, then load them on mount. The [Notes demo](/examples/notes) is temporary. Run `examples/notes` locally to see SQLite persistence.

`Nex.Store` tracks temporary HTTP state by page ID. A refresh gets a different ID. Expiry removes old entries but places no fixed cap on memory. See [sessions and flash](/docs/core_state_guide).

## How do I run behind HTTPS?

Set a stable `SECRET_KEY_BASE` on each instance. A reverse proxy can terminate TLS and forward WebSocket upgrades. Configure `NEX_LIVE_ORIGIN` when the public origin differs from the connection Nex receives. See [deployment](/docs/tutorial_06_deployment).
