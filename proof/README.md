# Nex proof suite

These [Lynx](https://github.com/josevalim/lynx) laws check specific properties of Elixir code with Lean. They run separately from the normal test suite and add no dependencies to published packages. The [CI workflow](../.github/workflows/ci.yml) runs both positive laws and negative controls in the dedicated `proofs` job.

## Run

Use Git, Elixir 1.20.5, OTP 29 and Lean 4.36.0. The runner searches PATH for
`lean` and `lake`, then checks `$XDG_CACHE_HOME/nex/lean-4.36.0/bin` (default
`~/.cache/nex/lean-4.36.0/bin`) for missing tools. Use a standard Mix environment
without custom build paths. Fetch project dependencies once in a clean checkout.

```sh
for project in framework nex_base installer; do
  (cd "$project" && MIX_ENV=test mix deps.get)
done
```

From the repository root, run all positive laws followed by the expected negative controls.

```sh
scripts/prove.sh --all
```

The runner downloads [official Lynx](https://github.com/josevalim/lynx/commit/0713aa301adb349e2d918c4e46120cb207f19f97)
at `0713aa301adb349e2d918c4e46120cb207f19f97` under `$XDG_CACHE_HOME/nex`
(default `~/.cache/nex`). To supply a clean checkout of that revision, set
`LYNX_DIR`. The runner leaves the upstream checkout untouched. It creates
a separate build checkout keyed by the revision and [local ETS patch](lynx/ets.patch),
and checks its source against the patched tree on every run. Generated Lean
files remain under `tmp/` in that build checkout. The runner compiles the
three packages in the test environment, then loads their BEAM files into a
separate Lynx invocation with law caching disabled.

Official Lynx [models ETS counter updates](https://github.com/josevalim/lynx/commit/720f0ec9a7405006bafab7f3c36b8f7c7158d06f).
The [ETS execution checks](ets_execution.md) also use Nex's local extension
for fully bound replacement keys and the Nex-specific TTL deletion predicate.
The pinned upstream revision does not include these extensions. Guarded
fallback keys are checked at the [match term level](coordination.md) and
in BEAM tests, outside these execution checks. Their conclusions depend on that model
faithfully representing those ETS operations. They do not establish the
correctness of the Erlang VM or cover arbitrary match specifications.

These commands run the positive suite, a selected file and the negative controls separately.

```sh
scripts/prove.sh
scripts/prove.sh proof/classification.exs
scripts/prove.sh --negative
```

The first negative control deliberately claims that `:head` is a page action. The second changes deletion by full row to deletion by key in an isolated copy of the ETS read path. The third raises a quota by one in an isolated copy of the admission branch. The fourth clears a nonempty NexBase filter after applying the production range operation. Expect four failed ExUnit groups in the negative log. The script checks the Lean equality rejection for each false claim and both counterexample schedules showing a lost refresh and a second admission. ExUnit counts law groups. The individual law names appear in Lean's timing output.

## How to read results

The positive suite contains 482 laws in 118 groups across 29 files. Of these, 421 range over variables. The 61 zero-argument laws include 37 fixed examples and 24 finite scenarios checked with `lynx_check`. The script prints the law count for each successful positive run. Variables can range over just one field in an otherwise fixed input. A law with variables does not imply full coverage of the API. Lynx flags fixed examples, and Elixir can flag unused clauses and constant conditions when the route proofs call extracted code on a restricted input domain.

For each requested positive file the runner parses the Elixir AST and counts explicit `law` and `laws` declarations. It expands the literal-list loop used by `base.exs` when counting generated laws. The total must agree with Lean's timing lines and ExUnit's single passing group summary. This detects missing runs and count mismatches. It does not match individual theorem names or evaluate arbitrary metaprogramming. Update the counting rule if a new generator uses a different shape.

Each law proves its own `ensures` expression under its `requires` assumptions within Lynx's translation and runtime model. A fixed example only covers those inputs. A finite concurrency scenario only covers the participants, events and schedules specified in the law. A `cutoff` call must be unreachable in the proved case. Some modules lift private function clauses from the checkout at proof compile time. These laws check the extracted logic independently of its caller and surrounding effects. The suite assumes correct translation, runtime modeling and Lean kernel behavior. Keep running integration, release and real browser tests.

The [classification laws](classification.exs) cover all eight listed reserved function names and classify every atom as protected exactly when it is one of `:post`, `:put`, `:patch`, `:delete`. They say nothing about string normalization, token validation or end-to-end routing.

## Regression checks

- [Request pattern and guard coverage](signature_audit.md) checks extracted binding and guard decisions for selected request shapes. [Callback clause attribution](request_audit.md) checks which stack patterns identify a rejected request. Neither establishes that every input reaches a specific HTTP response.
- [LiveView patches](live_page.md) include generated mount and event callbacks that reject `:__changed__` before Phoenix applies the patch. A fixture with a component target and markup in textarea text ignores every event name. This covers that compiled page, not arbitrary templates.
- [Rate limits](limits.md) check duration separation and admission under a two-caller race. [SSE framing](responses.md) includes two fixed preframed chunks. [Transport laws](transport.md) extend that check to arbitrary binary suffixes after `data: ` and `event: `, and cover event names beginning with CR or LF. Tests cover the remaining line splitting and streaming behavior.
- [Single-row queries](base.md) check the implicit two-row limit and selected explicit limits. [Result handling](composition.md) checks empty, single and two-row results independently of the database.
- [NexBase predicates](db_filters.md) check the SQL and ordered parameters of a public builder chain and the offset used after two update assignments. [Write statements](db_writes.md) cover selected batching, conflict and row-identity cases. [Runtime checks](db_runtime.md) cover result conversion and finite repository-switching scenarios. Real database tests remain necessary for driver behavior, returned rows and transaction isolation.

## Source inventory

This index groups all 65 Elixir source files under the three package `lib/` directories. Paths omit `.ex`. A link identifies a selection of properties or a data type used in a law. No row implies complete coverage. Examples, templates, website and third-party code have no standalone correctness claims.

| Files in `framework/lib/` | Scope |
| --- | --- |
| `nex/csrf`, `nex/route_discovery` | [Classification](classification.exs) and selected [route operations](routes.md), including [multi-segment matching and precedence](routing_extra.md), [route overlap](route_contracts.md) and [CSRF input selection](request_state.md) |
| `nex/check`, `nex/req`, `nex/signature`, `nex/navigation`, `nex/static`, `nex/page`, `nex/middleware` | [Request, matcher, static and guard-related cases](routes.md), [composed request and middleware behavior](routing_extra.md), [LiveView events, patches and static slots](live_page.md), [revalidation expiry](dispatch.md), [query merging, guard decisions and general cache timing](route_contracts.md), and [middleware cache hits](runtime.md) |
| `nex`, `nex/response`, `nex/websocket`, `nex/live_reload_socket`, `nex/live`, `nex/cookie` | [Response construction, process state and socket callbacks](responses.md) and [cookie max-age selection](request_state.md) |
| `nex/handler/page`, `nex/handler/lifecycle`, `nex/handler/responder`, `nex/handler/stream` | [Page ID, flash eligibility and encoding](responses.md), [page request cleanup](dispatch.md), [lifecycle state isolation](request_state.md) and [headers and status selection](transport.md) |
| `nex/store`, `nex/state_table`, `nex/session`, `nex/session_cleaner`, `nex/flash` | [Selected state laws](state.md), [serialized consumption](consumption.md), [simulated retries](transitions.md), [expiration, CAS terms and partial Flash removal](coordination.md), [bounded ETS execution](ets_execution.md), and [session decisions](request_state.md) |
| `nex/rate_limit` | [Fixed-window admission](limits.md) and [clock boundaries](state.md). Owner restarts and cleanup remain outside the proofs. |
| `nex/replicated_state` | [Replica admission](transitions.md) and [arbitrary proper-list quorum and expiration](coordination.md) under a supplied snapshot. Mnesia execution and partitions remain outside the proofs. |
| `nex/helpers`, `nex/server`, `nex/upload`, `nex/validator` | [Input handling](misc.md), [validator, upload and formatting decisions](inputs.md) and [listener defaults](runtime.md) |
| `nex/handler`, `nex/handler/api` | [Selected dispatch decisions](dispatch.md) and [API method selection](route_contracts.md). End-to-end routing and HTTP transport remain outside these laws. |
| `nex/handler/dispatch`, `nex/handler/errors`, `nex/handler/layout`, `nex/handler/websocket` | [Route destinations, error visibility, layout selection and socket context](transport.md). No rendering or socket upgrade execution. |
| `nex/endpoint`, `nex/router`, `nex/supervisor` | [Asset dispatch, exception handling and startup decisions](runtime.md). No server startup or Plug pipeline execution. |
| `nex/reloader` | [File event classification](route_contracts.md). No watcher or invalidation effects. |
| `nex/route_manifest` | [Allowed types and lookup decisions](boundaries.md) and [generated manifest clauses](route_contracts.md). No runtime module loading. |
| `nex/application` | [Structural check of the owner and supervision strategy](boundaries.md) only. No Lean theorem or OTP startup execution. |
| `nex/config`, `nex/env`, `nex/test`, `nex/token`, `nex/utils` | [Cache, environment, test defaults and module resolution](runtime.md) and [length guard](request_state.md). No environment I/O, signing or random generation. |
| `mix/tasks/nex.{build,check,dev,routes,server,start}` | [Mode, shell and route source selection](tooling.md) and [generated manifest clauses](route_contracts.md). No CLI, compiler or OS execution. |

| Files in remaining packages | Scope |
| --- | --- |
| `nex_base/lib/nex_base`, `nex_base/lib/nex_base/{conn,query}` | [Selected operations on query and connection data](base.md), [query composition](composition.md), [pagination and write scope](query_scope.md), [filter composition and SQL parameters](db_filters.md), [write SQL and transaction gates](db_writes.md), [result and connection handling](db_runtime.md) and [SQL fragments, cardinality and rollback results](database.md) |
| `nex_base/lib/nex_base/repo` | [Child specification identity](composition.md). Supervisor startup remains outside the proofs. |
| `nex_base/lib/nex_base/repo/{postgres,sqlite}` | [Configuration precedence and keyword merging](boundaries.md) with a source check for SQLite delegation. [Dynamic repo selection](db_runtime.md) checks process-local state for specific schedules. No Ecto startup or SQL execution. |
| `installer/lib/nex/new/{legacy,options}` | [Starter selection](misc.md) and [local requirements and command choices](tooling.md) |
| `installer/lib/mix/tasks/nex.new`, `installer/lib/nex/new/{generator,messages,template}` | [Retry paths, assigns, message delegation and template selection](tooling.md). No interactive CLI, EEx rendering, formatting or file generation. |
