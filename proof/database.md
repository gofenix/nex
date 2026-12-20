# NexBase SQL fragments and result handling

Run `scripts/prove.sh proof/database.exs`. The [laws](database.exs) call public
builders and compile selected private clauses from the [NexBase source](../nex_base/lib/nex_base.ex).
For rollback they extract the final case expression from the rollback branch of
`run/1`, binding its tag and transaction result as arguments. These are proofs
of the selected expressions. They do not check dispatch against omitted clauses
or run a repository, transaction, driver, or SQL engine.

## Construction

- For every nonnegative integer, including zero, an explicit limit survives
  both single-row setters. A maximum affected row count survives delete and
  rollback construction. The latter property concerns the query field only.
- With duplicate ignoring enabled and null defaults disabled, upsert retains
  both options and the supplied conflict target for every target term.
- Starting from an empty query, `in_list/3` with no values produces a filter
  that compiles to `1 = 0` with no parameters and an unchanged parameter index
  for every column, index and adapter. Head queries omit pagination for every
  limit, offset and adapter. SQLite uses `?` at every placeholder index.
- For the fixed source `items WHERE id = ?`, SQLite count generation emits
  `SELECT COUNT(*) FROM items WHERE id = ?` and preserves the supplied
  parameters for every count mode and separate table argument. PostgreSQL
  uses an exact count for `:exact` and a JSON explain plan for `:planned`
  and `:estimated`. These cases use a fixed qualified source and predicate,
  with arbitrary parameters and separate table arguments.

## Results

- With returning disabled and exact count requested, every driver count
  appears both in the result map and as the third tuple element, independently
  of the column names.
- With returning disabled, the empty list case produces a count-only map
  even when `single/1` is set. With returning enabled, an empty row list
  yields an error under `single/1` and `{:ok, nil, count}` under
  `maybe_single/1` with an exact count. If both flags are set, an empty
  data list fails the required-single check.
- Given a data map with one row, required-single extracts that row and
  preserves the total. With two rows, optional-single returns an error.
  These laws start at the cardinality helper and assume the supplied map
  shape. They do not cover normalization of arbitrary returned records.
- A matching rollback tag recovers either an inner success or error tuple
  for every tag and payload.
  With the two distinct atom tags in the law, every error reason passes through
  unchanged. Reference generation and rollback effects remain outside the proof.

The laws use default query fields unless explicitly set. Cutoffs restrict
translation of library paths the proofs do not need. No behavior of those
paths is assumed. See also [query construction](base.md) and
[composition](composition.md).
