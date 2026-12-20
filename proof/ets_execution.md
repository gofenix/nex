# ETS execution laws

Run `scripts/prove.sh proof/ets_execution.exs`. The [ten laws](ets_execution.exs)
exercise five scenarios with both a binary ID and a tagged tuple ID. These are
finite programs checked with `lynx_check` under the repository's Lynx ETS
extension. The retry cases use call depth 12 and the others use 8.
They complement the [predicate proofs](coordination.md).

## Production code under test

The proof module compiles both `Nex.StateTable.write_ets/3` clauses,
`replacement/2`, the recursive `literal_key?/1` predicate,
`lookup_ets/3`, and `data/1` directly from [state_table.ex](../framework/lib/nex/state_table.ex).
It extracts the ETS call from the local branch of `cleanup_expired/2`.
The match specifications for both `:ets.select_replace/2` and
`:ets.select_delete/2` are unchanged. To exercise retries, the proof compiles
the actual `change_row/4` loop with local reads and writes selected directly,
fixes the read and write clocks at 10, and supplies a pure map update callback.

## Expected outcomes

- An absent key can be inserted once. A different key, stale payload,
  integer versus float payload, or stale expiry rejects replacement. A fresh
  comparison succeeds and reusing the old snapshot fails. Both tuple keys are fully bound.
- Refreshing expiry from 10 to 11 preserves the row at time 10. Cleanup
  removes it exactly at 11 and returns zero on the now empty table.
  A stale replacement cannot resurrect it.
- Two writers start with the same existing row and the same expiry.
  Exactly one succeeds. The stored row must match the winner.
- If cleanup races a refresh at the deadline, either the refreshed row
  survives and zero rows are deleted or cleanup deletes one row and the
  stale refresh fails.
- Two callers update independent fields. Their return values must match
  their respective keys. The final map contains both writes and the
  original field, including schedules where a stale comparison forces a retry.

## Key selection and cleanup

Local updates bind the ID directly when it is a binary, number, safe atom,
or a tuple of such keys, including nested tuples. The fallback compares
the ID by exact equality in a guard and may scan the whole table. It handles
`:_`, atoms starting with `$`, lists, maps and any tuple containing an unsafe
part. The [term laws](coordination.md) check selected fallback decisions.
The [runtime tests](../framework/test/nex/state_table_test.exs) check colliding
rows on real ETS. The execution model excludes guarded key comparisons.

Run `MIX_ENV=test mix run bench/state_table.exs` from `framework/` to measure
`Nex.Store.update/3` for a binary ID and a custom tuple ID on 100,000 rows.
The benchmark reports seven batch timings in microseconds per update and
their median. It is separate from the correctness proofs.

The local extension also models the specific TTL cleanup match specification
that deletes rows whose deadline is at or before the supplied time. This
cleanup behavior is specific to Nex's patch at the pinned Lynx revision.

## Limits

Each anonymous ETS set contains at most one row. The model treats each
supported selection as one operation. No claim covers a multirow traversal,
an arbitrary match specification, every key or payload, or equivalence of
the extension with the OTP runtime. The fixed programs and clock do not
establish fairness under unbounded contention, progress through a clock
change, or behavior of Mnesia, RPC, or table-owner failure.
