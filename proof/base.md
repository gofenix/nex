# NexBase query construction

Run `bash scripts/prove.sh proof/base.exs`. The [laws](base.exs) call compiled public
NexBase functions with full `%NexBase.Query{}` and `%NexBase.Conn{}` structs.
Fields omitted in the theorem use their struct defaults. Each quantified
variable ranges over Lynx terms unless a precondition restricts it.

- **Connection and flags.** Adapter access and selection of the table
  `"items"` preserve the supplied adapter. The count, rollback, error, CSV and
  GeoJSON setters set the specified field regardless of its prior value.
  Both single-row setters enable their own flag and set an unbounded
  query's limit to 2 so a second match is observable. For any offset,
  `single/1` preserves an explicit limit of 1 and `maybe_single/1` preserves
  a limit of 0. The [composition laws](composition.md) check the results
  after rows have been fetched.
- **Filters.** Twenty generated laws use a fixed list of expected operator
  tags. From an empty filter list, each builder produces exactly one triple
  with its tag and the original column and value. The laws do not constrain
  filter ordering for a chain of calls.
- **Pagination.** For all pairs of integer endpoints, including negative
  and reversed ranges, `range/3` produces nonnegative limit and offset.
  Lean proves both inequalities by integer arithmetic after reduction.
- **Writes.** Delete, update, insert and upsert set their query type
  independently of the prior type. The examples use default options and
  the fixed payload `%{id: 1}` where required.

The larger Lean heartbeat budget allows reduction of nested struct updates.
These statements cover the fields named above. They do not establish SQL
generation, database behavior, validation of column names or returned records.
