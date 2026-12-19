# Nex proof suite

These opt-in [Lynx](https://github.com/josevalim/lynx) laws check specific properties of Elixir code with Lean. They run separately from the normal test suite and add no dependencies to published packages.

## Run

Use Elixir 1.20.5, OTP 29 and Lean 4.36.0 with both `lean` and `lake` on PATH. Fetch ordinary project dependencies once in a clean checkout.

```sh
for project in framework nex_base installer; do
  (cd "$project" && MIX_ENV=test mix deps.get)
done
```

From the repository root, run the suite with one command.

```sh
scripts/prove.sh
```

The first invocation downloads Lynx at revision `9d9f37cc8c5bfaab0f25f0f7ab0c9ad8d10ae5cc` under `$XDG_CACHE_HOME/nex` (default `~/.cache/nex`) and builds its Lean modules. Set `LYNX_DIR` to reuse a dedicated clean checkout at that revision. Run from a standard Mix environment without custom build paths. The script compiles all three packages in the test environment, loads their BEAM files into a separate Lynx Mix invocation, and disables law caching. Generated Lean files remain in the Lynx checkout under `tmp/`.

```sh
scripts/prove.sh proof/classification.exs
scripts/prove.sh --negative
```

The first negative control deliberately claims that `:head` is a page action. The second changes deletion by full row to deletion by key in an isolated copy of the ETS read path. Expect two failed ExUnit groups in the log. The script requires both the rejected claim and a schedule showing the lost refresh. ExUnit counts law groups. The individual law names appear in Lean's timing output.

## How to read results

The positive suite contains 114 laws in 33 groups. Of these, 96 range over variables, 13 check fixed examples and 5 use `lynx_check` on finite scenarios. Variables can range over just one field in an otherwise fixed input. A law with variables does not imply full coverage of the API. Lynx flags the 13 fixed examples, and Elixir can flag unused clauses and constant conditions when the route proofs call extracted code on a restricted input domain.

Each law proves its own `ensures` expression under its `requires` assumptions within Lynx's translation and runtime model. A fixed example only covers those inputs. A finite concurrency scenario only covers the participants, events and schedules specified in the law. A `cutoff` call must be unreachable in the proved case. Some modules lift private function clauses from the checkout at proof compile time. These laws check the extracted logic independently of its caller and surrounding effects. The suite assumes correct translation, runtime modeling and Lean kernel behavior. Keep running integration, release and real browser tests.

The [classification laws](classification.exs) cover all eight listed reserved function names and classify every atom as protected exactly when it is one of `:post`, `:put`, `:patch`, `:delete`. They say nothing about string normalization, token validation or end-to-end routing.

## Source inventory

This index groups all 64 Elixir source files under the three package `lib/` directories. Paths omit `.ex`. A link identifies a selection of properties or a data type used in a law. No row implies complete coverage. Examples, templates, website and third-party code have no standalone correctness claims.

| Files in `framework/lib/` | Scope |
| --- | --- |
| `nex/csrf`, `nex/route_discovery` | [Classification](classification.exs) and selected [route operations](routes.md) |
| `nex/check`, `nex/req`, `nex/signature`, `nex/navigation`, `nex/static`, `nex/page`, `nex/middleware` | [Request, matcher, static and guard-related cases](routes.md) and [revalidation expiry](dispatch.md) |
| `nex`, `nex/response`, `nex/websocket`, `nex/live_reload_socket`, `nex/live`, `nex/cookie` | [Response construction, process state and socket callbacks](responses.md) |
| `nex/handler/page`, `nex/handler/lifecycle`, `nex/handler/responder`, `nex/handler/stream` | [Page ID, flash eligibility and encoding](responses.md) and [page request cleanup](dispatch.md) |
| `nex/store`, `nex/state_table`, `nex/session`, `nex/session_cleaner`, `nex/flash`, `nex/rate_limit` | [Selected state laws](state.md). Fixed 60-second buckets change between seconds 59 and 60. This does not imply a rolling-window limit. |
| `nex/helpers`, `nex/server`, `nex/upload`, `nex/validator` | [Input handling](misc.md) |
| `nex/handler`, `nex/handler/api` | [Selected dispatch decisions](dispatch.md). End-to-end routing and HTTP transport remain outside these laws. |
| `nex/handler/dispatch`, `nex/handler/errors`, `nex/handler/layout`, `nex/handler/websocket` | Excluded dispatch, runtime module selection, rendering and socket upgrades |
| `nex/endpoint`, `nex/router`, `nex/supervisor`, `nex/reloader`, `nex/route_manifest` | Excluded server lifecycle, Plug pipelines, filesystem and code loading |
| `nex/config`, `nex/env`, `nex/replicated_state`, `nex/test`, `nex/token`, `nex/utils` | Excluded environment, Mnesia, integration fixtures, signing and random generation |
| `mix/tasks/nex.{build,check,dev,routes,server,start}` | Excluded CLI integration, compiler, terminal and OS interactions |

| Files in remaining packages | Scope |
| --- | --- |
| `nex_base/lib/nex_base`, `nex_base/lib/nex_base/{conn,query}` | [Selected operations on query and connection data](base.md) |
| `nex_base/lib/nex_base/repo`, `nex_base/lib/nex_base/repo/{postgres,sqlite}` | Excluded Ecto adapters, SQL execution and transaction behavior |
| `installer/lib/nex/new/{legacy,options}` | [Starter selection](misc.md) |
| `installer/lib/mix/tasks/nex.new`, `installer/lib/nex/new/{generator,messages,template}` | Excluded interactive CLI, EEx, formatting and file generation |
