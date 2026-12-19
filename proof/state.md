# State laws

These [laws](state.exs) separate calls to compiled Nex modules from narrower checks of
expressions extracted from the current source. Run `bash scripts/prove.sh proof/state.exs`.

## Compiled modules

- For all row IDs, payloads and expirations, `StateTable.data/1` returns the payload. The missing row case agrees with an empty payload.
- The message `:other` leaves every Store and SessionCleaner callback state intact. This excludes cleanup scheduling and logging.
- Two finite programs exercise page ID isolation and session cleanup under every modeled interleaving. Parent and child use distinct page IDs. The child reads its own flash snapshot twice, clears its session ID, dirty flag and snapshot, and retains its page ID. The parent still sees its own snapshot. The tests start in a fresh Lynx runtime with concrete IDs and values. They bypass both page ID generation and the session fallback for absent snapshots.

## Extracted branches

The proof compiles the private `lookup_ets/3` definition directly from the source AST.
At clock 9, an entry expiring at 9 returns nil and disappears. In a second program,
a child races that lookup by installing a row expiring at 10. Across all modeled
schedules of this pair of processes the read returns nil or the fresh row, and the
fresh row remains after the writer signals completion. This is an exhaustive check
of one bounded scenario, not a theorem over arbitrary numbers of clients.

The [negative control](negative/refresh.exs) changes exactly one call in the extracted
definition, replacing object deletion with key deletion. At the same dispatch
depth Lynx exhibits a schedule in which the reader sees the old row, the writer
refreshes it, and the reader deletes the replacement. The final lookup returns
an empty list. No production file is modified.

Three laws check the filter expression taken from the Flash removal comprehension.
For any unrelated error version, an info snapshot at version 1 cannot select a
replacement at version 2, while a matching snapshot at version 2 can. The
`:all` branch accepts every key and version map. The full removal callback
did not reduce through Enum and the generated loop. The [consumption laws](consumption.md)
check the subsequent removal decision with explicit key lists under serialized
writes. Atomic consumption across competing requests remains unproved.

The rate limit law substitutes an explicit clock for the sole clock read in
`bucket_key/3`. For every prefix and key, seconds 59 and 60 map to buckets 0 and
1 for a 60-second window. This shows why the fixed buckets differ from a
sliding window. With independent counters starting empty, a limit of one would
permit both calls one second apart. This law proves the key split. [Admission laws](limits.md) also check counters in adjacent buckets.

## Boundaries

The dispatcher in `StateTable.lookup/3` reaches application configuration.
Translating it or `System.system_time/1` directly hit cycles through Inspect and
Enum. The pinned translator models ETS lookup, object deletion and counter updates but lacks
`select_replace/2` and `select_delete/2`. [Transition laws](transitions.md) cover simulated CAS retries and the
majority predicate. No proof covers the actual ETS compare-and-swap operation,
cookie persistence, Mnesia transactions or network failures. The source extraction and clock substitution are
outside the Lean kernel.
