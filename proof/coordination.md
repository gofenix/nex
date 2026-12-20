# State coordination

Run `scripts/prove.sh proof/coordination.exs` for eight quantified laws and one
bounded concurrent check in [coordination.exs](coordination.exs).

## Replica admission

The transaction predicate comes from `Nex.ReplicatedState.transaction/1`.
The harness supplies the local node and the table metadata. With majority
enabled, admission is equivalent to all three conditions below.

- At least three replicas are disk copies.
- Active copies outnumber the total of disk, RAM and disk-only copies minus
  the active count.
- The local node belongs to the active list.

The law quantifies over arbitrary local nodes and four proper lists. Requiring
nonnegative lengths excludes improper lists because their length raises.
For example, `:a` with active `[:a, :b]`, disk `[:a, :b, :c]` and two empty
lists meets the precondition and passes the gate. Replacing the active list
with `[:b, :c]` meets the precondition and fails the gate. Lean uses the
proper-list characterization of length and integer arithmetic. Membership
uses the list branch, so the generic Enumerable cutoff is unreachable.
Disabling majority rejects even unconstrained inputs. As in
[transitions](transitions.md), the snapshot is supplied. Uniqueness, partition
recovery and Mnesia transactions remain outside the theorem.

## Expiration and compare-and-swap

For arbitrary integer deadlines and clocks, the two lookup guards accept
exactly the future deadlines. The two cleanup guards select the complement,
including equality. The extractor checks the match-spec layout and applies
the actual Erlang comparison operator to the row deadline and clock.
This covers the decision at a given time, not a sweep racing a write.

Two callers use the production missing-row clause of `write_ets/3` on the
same key. At depth four in Lynx's ETS model exactly one caller succeeds and
the row contains that caller's payload and expiry. For existing rows the
proof stops at the argument to `:ets.select_replace/2`. The generated terms
for `"id"` and `{:page, "id"}` bind the entire key in the match head. Both
check the expiry and compare the old payload by exact equality. For
`{:_, key}` with an arbitrary second element the fallback compares both
the key and payload as exact constants. All three laws range over old and
new payloads and deadlines. A fourth law checks that selected nested
`:"$01"`, `:_`, list and map patterns take the guarded path. These recursive
checks hold for all sufficiently large call depths. The `Enumerable.reduce/3`
cutoff is unreachable because `Tuple.to_list/1` always supplies a list.

The [ETS execution checks](ets_execution.md) exercise selected fully bound
specifications in bounded scenarios using Nex’s local Lynx extension. They
assume the model implements those operations correctly. They do not cover
guarded replacement execution or establish atomicity in the VM.

## Flash

- For a request with an existing snapshot, writing an info message changes
  both views of the message. The storage callback installs the supplied new
  version and preserves an unrelated user field. The process snapshot
  retains the old version. Reference creation and storage are external.
- The actual selection predicate for the info key with arbitrary reference
  versions succeeds exactly when the references are identical.
- Given a supplied selection of just the info key from two messages, the
  partial removal callback returns the selected message, keeps the other
  message and its version, and preserves the unrelated user field. Lean
  unfolds the production Map.drop and Map.take equations on the singleton
  list. The generic enumerable and exception branches are unreachable.

These independent properties extend [consumption](consumption.md). They do
not connect selection to removal through the comprehension, or model session
persistence and simultaneous consumption by multiple requests.
