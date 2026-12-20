# NexBase runtime decisions

Run `scripts/prove.sh proof/db_runtime.exs`. The [35 laws](db_runtime.exs)
compile clauses and expressions from [NexBase](../nex_base/lib/nex_base.ex).
They complement the [database](database.md) and [query scope](query_scope.md)
proofs. SQL execution, locking, commits and driver metadata are outside Lynx.

## Connections and transactions

- The callback decision forwards every `{:error, reason}` to the supplied
  rollback continuation with that reason. It preserves every `{:ok, value}`
  unchanged. The laws observe the continuation call. They do not execute
  Ecto's rollback or prove durability.
- Three bounded checks run with a worker process. They verify restoration of
  the previous dynamic repo after normal return and after a throw, and check
  that the parent's repo stays unchanged on normal return. The source's
  dynamic calls to `put_dynamic_repo/1` are specialized to the PostgreSQL
  repo, using the actual Ecto-generated getter and setter.
- The nested check executes the transaction's process-dictionary store and
  `after` cleanup around a supplied function in place of the database call.
  Starting without a connection, the inner scope sees its own connection,
  the outer scope resumes its previous connection and the final lookup
  returns `nil`. These checks use fixed names and depths 4 or 8.

## Paging and results

- Offset-only suffixes use SQLite's unbounded limit or PostgreSQL's bare
  offset for every integer offset. Both limit and offset appear in order
  for every pair of integers in the SQLite branch. These laws check the
  rendered bytes using decimal integer conversion. They make no claim
  about a database accepting negative page arguments.
- The lifted query assignments from `fetch_one/2` turn a delete into a read,
  reset output and cardinality flags, and preserve the table, schema,
  connection, filters and offset. Missing limits become two. Every integer
  limit is capped at two, including zero and one.
- Ordinary and counted successes unwrap with their payloads intact. A
  singleton list of rows unwraps under `single`. A singleton list **error**
  stays intact. The count expression retains driver errors, accepts integer
  scalar counts and top-level JSON plan rows, and rejects an empty result.
  RPC errors pass through. A two-row RPC with head and count enabled reports
  two and omits the data.

## Data conversion

- The column-width guard selects the exception branch for a one-value
  row with zero or two names, and the conversion branch for one name.
  The proof labels the two terminals before constructing the exception.
  A separate law executes the conversion of two arbitrary values under
  fixed names. A one-column GeoJSON feature without a geometry column
  keeps its arbitrary property value and has null geometry.
- The binary CSV escape clause handles the fixed comma and embedded-quote
  cases. After fields have been serialized, the final CSV assembly returns
  only the header for no rows, and preserves the newline even when a
  singleton row's serialized body is empty. The body law covers arbitrary
  binary data for a fixed header.
- For every binary capture, the actual SQLite placeholder replacement
  callback emits a question mark followed by the unchanged capture. The
  SQL transaction gate bypasses PostgreSQL and distinguishes two fixed
  SQLite inputs after ASCII folding. Neither the regular expression's
  recognition of SQL tokens nor case conversion is proved here.

The [runtime regressions](../nex_base/test/nex_base/runtime_contract_test.exs)
and [connection tests](../nex_base/test/nex_base/connection_scope_test.exs)
check real SQLite behavior, including ignored errors inside a surrounding
transaction, quoted identifiers, repeated parameters and multi-digit slots.
Set `NEX_BASE_TEST_POSTGRES_URL` to a disposable local database for the
PostgreSQL checks. Library cutoffs in the laws apply only to paths that
these inputs do not need.
