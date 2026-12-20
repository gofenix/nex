# Repository configuration and route manifests

Run `scripts/prove.sh proof/boundaries.exs`. The [suite](boundaries.exs) checks
seven quantified laws in two groups. Two additional source checks run while
compiling the harness and do not count as Lean theorems.

## Repository initialization

The compiler extracts the body of `NexBase.Repo.Postgres.init/2`. It replaces
the two Application environment reads with their results, retaining the
original name lookup, precedence decision, `Keyword.merge/2` and return tuple.

- For the name `:worker`, a configured pool size overrides the caller's pool
  size and preserves both name and database, regardless of the defaults.
- With no name, the default pool size overrides the caller's pool size even
  when the harness supplies another possible named lookup result.
- With the name present and a nil lookup result, defaults apply and the
  caller's name survives.
- An empty named keyword list takes precedence over defaults and leaves the
  caller's options unchanged.

These are fixed keyword layouts with arbitrary values. The nonempty merges
hold at every dispatcher depth from eight onward. The exception and Access
protocol cutoffs are unreachable on these lists. A source check requires the
SQLite module under the adapter availability condition to delegate
`init(type, config)` to the Postgres module. The proofs exclude application
environment lookup, adapter availability, Ecto startup and database effects.

## Manifest selection

The guard in `Nex.RouteManifest.routes/2` accepts exactly `:pages` and `:api`.
The body is checked separately after module-name construction. With a supplied
successful load result, both types reach the lookup with their original type
and supplied manifest. The harness records the target and argument at that
call site. With a failed load the body returns nil. The proof does not run
module resolution, loading or dynamic dispatch. The [generated clauses](route_contracts.md)
are checked separately.

## Application startup

A source check requires the body of `Nex.Application.start/2` to call
`Supervisor.start_link/2` with the rate-limit owner, its named table and
the one-for-one strategy. It does not prove child startup, restart behavior
or table ownership.
