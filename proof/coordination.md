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
proof in this file stops at the argument to `:ets.select_replace/2`. It checks the generated
terms for a binary key and a tagged tuple key with arbitrary payload,
expiry and replacement values. Both specs preserve the expected expiry and
compare old data as an exact constant. The tuple branch also compares the key
as a constant. The [ETS execution checks](ets_execution.md) exercise selected
specifications in bounded scenarios using Nex’s local Lynx extension. They
assume the model implements those operations correctly and do not establish
atomicity of replacement in the VM.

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
