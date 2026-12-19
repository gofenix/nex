# NexBase composition laws

Run `scripts/prove.sh proof/composition.exs` with the pinned Lynx checkout
and Lean toolchain. The [suite](composition.exs) contains 18 laws in three
groups. It calls the compiled builders and supervisor facade. Variables
range over Lynx terms except for the integer range endpoints. Omitted
struct fields have their declared defaults.

## Single-row results (6)

The proof module loads the private `handle_single/2` and `cardinality_error/1`
definitions from NexBase source. Each law passes the query produced by the
public setter to the actual result handler.

- An empty counted page produces an error for `single/1` and
  `{:ok, nil, total}` for `maybe_single/1`, for any total.
- For any one row, the required case unwraps it to `{:ok, row}` and the
  optional counted case returns `{:ok, row, 3}` for a supplied total of 3.
- Two arbitrary rows produce the error tag in the required uncounted case
  and the optional counted case, even if their values are identical.

The SQLite integration tests check that SQL actually returns enough rows
to distinguish duplicates and that both modes reject them with and without
counts.

## Predicate composition and repo identity (4)

- `chain` checks the complete ordered list after equality followed by
  greater-than, including both original column/value pairs. The columns
  and values need not be distinct.
- `separate` checks that adding a negated equality leaves the positive
  equality intact. `negative` checks the negated list in the reverse call
  order. Both predicates target the same column with independent values.
- `child` checks that an explicit connection with any name gives the child
  ID `{NexBase.Repo, name}`. It does not start a supervisor.

## Query modifiers (8)

- `sort` checks descending then ascending priority for two columns.
  `project` checks the exact two-element selection, including duplicates.
- `window` and `start_offset` check the inclusive limit
  `max(0, right - left + 1)` and offset `max(0, left)` for every pair of
  integers. The limit uses the original left endpoint even when negative.
- `scoped_delete` preserves any existing filter field. `scoped_update`
  preserves an equality predicate through update and selection.
  `payload` and `returning` check that selecting one column after updating
  a single-key map preserves its ID value and enables returning.

## Boundaries

The builder laws cover default options,
atom equality negation, list projections and an explicit connection.
The recursive definitions use Lean partial fixpoints. The proofs establish
successful results on the stated inputs without relying on cutoff branches
for binary operators, default connection lookup, string parsing, protocol
dispatch or errors. They do not cover arbitrary chain lengths, option
parsing, SQL generation, adapter behavior or database effects.

Installer directory generation calls platform path functions, and option
parsing checks the filesystem. Those paths are outside this suite. No
stand-in path or filesystem implementation is used.
