# Replica admission and store retries

Run `scripts/prove.sh proof/transitions.exs` to check ten laws in three groups.

## Replica admission

The extractor matches the transaction body in `Nex.ReplicatedState`, including
the bindings for active replicas and disc copies, the abort branch and the
following operation call. It compiles the condition of `unless` with explicit
inputs for the local node and table information. True means the gate admits
the operation.

* `outnumber` replaces the four list lengths in the final comparison with
  arbitrary integers. Lean proves that the comparison holds exactly when
  active copies outnumber the total of all three copy classes minus active
  copies. Interpreting that difference as inactive copies assumes disjoint
  copy classes, unique entries and an active subset of the configured copies.
* Seven closed examples evaluate the full gate on lists. One of three fails,
  two of three pass with the local node second, and two of three fail when
  the local node is absent. Disabling majority or configuring only two disc
  copies fails even with all copies active. A fourth RAM or disc-only copy
  turns two active votes into a tie. Lynx flags these as single examples.
  The list path uses direct membership. The generic `Enumerable.member?/2`
  fallback is cut off.

The checks assume a supplied snapshot. They do not establish snapshot
consistency, partition behavior, transaction isolation or Mnesia abort semantics.

## Store retries

The harness compiles `Nex.StateTable.change_row/4` with its clock fixed at
100 ms and imports the production `data/1`. It extracts the anonymous
callbacks from `Nex.Store.update/3` and `delete/1`. Each scenario runs in a
fresh worker with a private row and write log. Lookup returns the scripted
live row or nil. The first write installs a competing row and returns false.
Any later write stores its proposal and returns true. The assertions inspect
the expected and proposed rows of every attempt, the final row and the result.

* `recompute` starts with a missing row. The failed insert proposes 1.
  The retry increments the winner's 5 to 6, preserves its unrelated key,
  sets expiry to 110 ms with a 10 ms TTL and returns 6.
* `keep_winner` starts with a present key. A competing deletion also changes
  another key. The retry sees the target absent, returns `:ok` and makes no
  second write, preserving the winner's data and expiry.

These are two controlled interleavings at Lynx depth 8. The worker isolates
the dictionary and reports its result to the parent. The competing write is
injected directly. The harness assumes CAS outcomes independently of row
equality. It proves neither ETS atomicity nor termination under repeated
contention. Table dispatch, expiry filtering and real clocks are outside scope.
