# Nex architecture

## From a file to a response

Nex discovers page modules in `src/pages/` and HTTP endpoints in `src/api/`. A filename such as `[id].ex` captures a path parameter. Shared components belong in `src/components/`.

- **Interactive pages** use `Nex.Page`. Nex serves the initial HTML, supplies the browser scripts and mounts Phoenix LiveView on connection. Each connected page owns its state. Event handlers return changed fields, and LiveView sends the resulting updates over the socket.
- **Native pages** use `Nex`. They render HTML on request, at build time or with incremental regeneration. Only plain server-rendered pages expose HTTP form handlers.
- **API routes** use HTTP method functions. These and native form handlers receive `Nex.Req`. LiveView events never add HTTP routes.

The [framework contract](../NEX_CONTRACT.md) defines callback signatures, routing precedence and response types. The [deployment guide](../website/priv/docs/tutorial_06_deployment.md) explains how `mix nex.build` prepares a production route manifest and static pages.

## Packages

| Directory | Responsibility |
| --- | --- |
| [framework](../framework/) | `nex_core` implements routing, HTTP, LiveView integration and Mix tasks. |
| [installer](../installer/) | `nex_new` generates applications from the basic and SaaS templates. |
| [nex_base](../nex_base/) | `nex_base` provides a SQL query builder for PostgreSQL and SQLite. |

The [release process](VERSIONING.md) keeps package versions synchronized. Applications in this checkout use local dependencies.

## Applications and tests

The [example catalog](../examples/catalog.exs) supplies the [gallery](../examples/), batch tests, compatibility checks and CI matrix. Each example owns its tests. Shared infrastructure lives in [test support](../examples/test_support/) and [common assets](../examples/shared/static/). The [SaaS templates](../installer/lib/nex/new/templates/saas/) define the starter shown in [Dashboard](../examples/dashboard/).

[Best of Elixir](../showcase/bestof_ex/) runs alongside the six examples in CI. Framework endpoint tests cover SSE and LiveView updates.

The [documentation site](../website/) reads the root version and example catalog. Edit application guides in [website/priv/docs](../website/priv/docs/) and contributor guides in this directory.

## Repository checks

Run `bash scripts/check-structure.sh` from the root to check the catalog, documentation links and directory layout. Keep archived package snapshots and scratch files outside the checkout. See [Contributing](../CONTRIBUTING.md) for the test commands.
