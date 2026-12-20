# NexBase write SQL and transaction gates

Run `scripts/prove.sh proof/db_writes.exs`. The [suite](db_writes.exs) reads
the [production implementation](../nex_base/lib/nex_base.ex) at compile
time. Two groups check 22 laws with variables and 10 fixed examples.

## What is proved

- The cap predicate accepts exactly nonnegative integers. This covers the
  validation inside the capped branch. An absent cap skips that branch.
  A PostgreSQL delete with an arbitrary filter value uses both `tableoid`
  and `ctid` in the candidate subquery and outer predicate, with the same
  schema and table on both sides. The SQLite example uses a supplied `oid`
  alias, ordering and a zero limit.
- For arbitrary PostgreSQL update and filter values, the one-column update
  binds the assignment at `$1`, starts the filter at `$2` and passes the
  two values in that order. Two-row inserts cover one and two columns,
  including an omitted field bound as `nil`. Payloads range over Lynx terms,
  including values that a SQL driver may reject. The row normalization law
  preserves an arbitrary value when nulls are enabled. A single nil field
  disappears when the database should provide the default.
- With arbitrary values and the key sequence X, X, Y, X, batching without
  null defaults groups the adjacent X rows and leaves the final X row
  after Y. With null defaults, X, Y, X becomes a single two-column batch.
  Two empty rows between ordinary batches produce two separate default
  inserts. Flattening three query results with counts 2, 0, 1 preserves
  three arbitrary returned rows in order and yields count 3. The same
  counts without RETURNING yield no row data.
- An explicit conflict target wins for any supplied catalog result.
  Examples cover an inferred PostgreSQL key, updating only non-key columns,
  a key-only conflict, and SQLite's empty-column upsert. Ordinary inserts
  and untargeted duplicate suppression ignore the column list for their
  conflict clause. Other examples check escaped quotes, qualified and
  unqualified targets, SQLite ASCII folding and PostgreSQL case preservation.
- For arbitrary payloads, the transaction gate covers a two-row insert,
  single-row cardinality checks on returning writes, SQLite returning
  writes and SQLite's implicit upsert return. One non-returning PostgreSQL
  insert stays on the direct path. In the transaction callback, any
  `{:error, reason}` selects rollback with that reason, while a counted
  success passes through unchanged. [Database laws](database.md) cover
  result cardinality separately.

## Proof boundaries

The extraction preserves the SQL assembly and bind expressions. Instead of
executing a repository call it observes the inputs to `execute_write/5`,
before RETURNING is appended. It supplies a catalog key list, an available
SQLite rowid alias, compiled WHERE SQL and parameters, and ORDER BY SQL.
It also records the starting index passed to the filter compiler. The
rollback branch is observed as a tagged value. These substitutions leave
database execution, catalog discovery, actual transaction isolation and
driver metadata outside the proof. [Filter laws](db_filters.md) check
filter compilation separately.

Batching starts after row normalization. It pairs each singleton row with
the result of `Map.keys/1` before grouping. The dispatch check observes
the column list and rows at each insert call. The flattening check takes
driver results as inputs.

The examples use fixed SQL shapes, identifiers and row counts. They do
not assume a specific map iteration order. The update uses the singleton
enumeration theorem. Unused protocol, error and Unicode paths are cut off.
The suite does not establish arbitrary schema validity or driver support.

The [database regressions](../nex_base/test/nex_base/write_identity_test.exs)
exercise SQLite case collisions, NOCASE conflicts, Unicode identifiers,
missing row identity and unknown RETURNING fields. One test deliberately
removes a metadata column after a real SQLite delete and verifies rollback.
Set `NEX_BASE_TEST_POSTGRES_URL` to include the quoted PostgreSQL column test.
