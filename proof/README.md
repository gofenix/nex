# Nex proof suite

These [Lynx](https://github.com/josevalim/lynx) laws check specific properties of Elixir code with Lean. They run separately from the normal test suite and add no dependencies to published packages. The [CI workflow](../.github/workflows/ci.yml) runs both positive laws and negative controls in the dedicated `proofs` job.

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

The counter laws need the ETS model proposed in [Lynx PR #101](https://github.com/josevalim/lynx/pull/101). The first invocation downloads the [Lynx fork](https://github.com/gofenix/lynx/commit/8a6d4abe610d45d74377de4e0768b4ecc6bef30f) at revision `8a6d4abe610d45d74377de4e0768b4ecc6bef30f` under `$XDG_CACHE_HOME/nex` (default `~/.cache/nex`) and builds its Lean modules. Set `LYNX_DIR` to reuse a dedicated clean checkout at that revision. Run from a standard Mix environment without custom build paths. The script compiles all three packages in the test environment, loads their BEAM files into a separate Lynx Mix invocation, and disables law caching. Generated Lean files remain in the Lynx checkout under `tmp/`.

```sh
scripts/prove.sh proof/classification.exs
scripts/prove.sh --negative
```

The first negative control deliberately claims that `:head` is a page action. The second changes deletion by full row to deletion by key in an isolated copy of the ETS read path. The third raises a quota by one in an isolated copy of the admission branch. Expect three failed ExUnit groups in the negative log. The script requires the rejected claim and both counterexample schedules showing a lost refresh and a second admission. ExUnit counts law groups. The individual law names appear in Lean's timing output.

## How to read results

The positive suite contains 190 laws in 58 groups. Of these, 159 range over variables, 22 check fixed examples and 9 use `lynx_check` on finite scenarios. The script prints the law count for each successful positive run. Variables can range over just one field in an otherwise fixed input. A law with variables does not imply full coverage of the API. Lynx flags fixed examples, and Elixir can flag unused clauses and constant conditions when the route proofs call extracted code on a restricted input domain.

Each law proves its own `ensures` expression under its `requires` assumptions within Lynx's translation and runtime model. A fixed example only covers those inputs. A finite concurrency scenario only covers the participants, events and schedules specified in the law. A `cutoff` call must be unreachable in the proved case. Some modules lift private function clauses from the checkout at proof compile time. These laws check the extracted logic independently of its caller and surrounding effects. The suite assumes correct translation, runtime modeling and Lean kernel behavior. Keep running integration, release and real browser tests.

The [classification laws](classification.exs) cover all eight listed reserved function names and classify every atom as protected exactly when it is one of `:post`, `:put`, `:patch`, `:delete`. They say nothing about string normalization, token validation or end-to-end routing.

## Regression checks

- [Request pattern and guard coverage](signature_audit.md) checks extracted binding and guard decisions for selected request shapes. [Callback clause attribution](request_audit.md) checks which stack patterns identify a rejected request. Neither establishes that every input reaches a specific HTTP response.
- [LiveView patches](live_page.md) include generated mount and event callbacks that reject `:__changed__` before Phoenix applies the patch. A fixture with a component target and markup in textarea text ignores every event name. This covers that compiled page, not arbitrary templates.
- [Rate limits](limits.md) check duration separation and admission under a two-caller race. [SSE framing](responses.md) includes two fixed preframed chunks. Tests cover the remaining line splitting and streaming behavior.
- [Single-row queries](base.md) check the implicit two-row limit and selected explicit limits. [Result handling](composition.md) checks empty, single and two-row results independently of the database.

## Source inventory

This index groups all 65 Elixir source files under the three package `lib/` directories. Paths omit `.ex`. A link identifies a selection of properties or a data type used in a law. No row implies complete coverage. Examples, templates, website and third-party code have no standalone correctness claims.

| Files in `framework/lib/` | Scope |
| --- | --- |
| `nex/csrf`, `nex/route_discovery` | [Classification](classification.exs) and selected [route operations](routes.md), including [multi-segment matching and precedence](routing_extra.md) |
| `nex/check`, `nex/req`, `nex/signature`, `nex/navigation`, `nex/static`, `nex/page`, `nex/middleware` | [Request, matcher, static and guard-related cases](routes.md), [composed request and middleware behavior](routing_extra.md), [LiveView events, patches and static slots](live_page.md) and [revalidation expiry](dispatch.md) |
| `nex`, `nex/response`, `nex/websocket`, `nex/live_reload_socket`, `nex/live`, `nex/cookie` | [Response construction, process state and socket callbacks](responses.md) |
| `nex/handler/page`, `nex/handler/lifecycle`, `nex/handler/responder`, `nex/handler/stream` | [Page ID, flash eligibility and encoding](responses.md) and [page request cleanup](dispatch.md) |
| `nex/store`, `nex/state_table`, `nex/session`, `nex/session_cleaner`, `nex/flash` | [Selected state laws](state.md), [serialized consumption](consumption.md) and [simulated retries](transitions.md) |
| `nex/rate_limit` | [Fixed-window admission](limits.md) and [clock boundaries](state.md). Owner restarts and cleanup remain outside the proofs. |
| `nex/replicated_state` | [Replica admission](transitions.md) under a supplied snapshot. Mnesia execution and partitions remain outside the proofs. |
| `nex/helpers`, `nex/server`, `nex/upload`, `nex/validator` | [Input handling](misc.md) |
| `nex/handler`, `nex/handler/api` | [Selected dispatch decisions](dispatch.md). End-to-end routing and HTTP transport remain outside these laws. |
| `nex/handler/dispatch`, `nex/handler/errors`, `nex/handler/layout`, `nex/handler/websocket` | Excluded dispatch, runtime module selection, rendering and socket upgrades |
| `nex/application`, `nex/endpoint`, `nex/router`, `nex/supervisor`, `nex/reloader`, `nex/route_manifest` | Excluded server lifecycle, Plug pipelines, filesystem and code loading |
| `nex/config`, `nex/env`, `nex/test`, `nex/token`, `nex/utils` | Excluded environment, integration fixtures, signing and random generation |
| `mix/tasks/nex.{build,check,dev,routes,server,start}` | Excluded CLI integration, compiler, terminal and OS interactions |

| Files in remaining packages | Scope |
| --- | --- |
| `nex_base/lib/nex_base`, `nex_base/lib/nex_base/{conn,query}` | [Selected operations on query and connection data](base.md) and [query composition](composition.md) |
| `nex_base/lib/nex_base/repo` | [Child specification identity](composition.md). Supervisor startup remains outside the proofs. |
| `nex_base/lib/nex_base/repo/{postgres,sqlite}` | Excluded Ecto adapters, SQL execution and transaction behavior |
| `installer/lib/nex/new/{legacy,options}` | [Starter selection](misc.md) |
| `installer/lib/mix/tasks/nex.new`, `installer/lib/nex/new/{generator,messages,template}` | Excluded interactive CLI, EEx, formatting and file generation |
