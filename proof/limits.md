# Rate limit admission

Run `scripts/prove.sh proof/limits.exs` with the pinned Lynx revision.
The proofs extract `Nex.RateLimit.admit/2` from the source. They supply a
public, anonymous ETS set in place of the module's named table and use
explicit bucket IDs. The [clock boundary law](state.md) checks how two
neighboring timestamps produce different IDs. It also checks that at second
120, durations 61 and 90 produce distinct IDs despite sharing bucket index 1.

- For every integer count and maximum, including equality, the decision
  after the atomic increment returns `:ok` exactly when the count is at
  most the maximum. Above it the result is `{:error, :rate_limited}`.
  These two laws take the increment's result as input.
- With two callers racing on a missing bucket and a quota of one,
  every modeled schedule admits exactly one caller. Both attempts count
  and the stored row ends with count 2 and expiration 60.
- A sequential scenario exhausts one bucket and confirms a new window,
  a different duration, a second client and a second prefix each have an independent quota.
  It checks expiry values in both adjacent buckets.

The concurrent and sequential laws run the extracted increment and decision
together. They cover only the stated programs. They do not prove an arbitrary
number of arrivals, configuration, clock behavior, table ownership, cleanup,
resets, middleware or cross-node limits. Separate BEAM tests exercise a
cold application with 32 callers, request death and owner/application restart.

The [negative control](negative/limit.exs) changes only the extracted
threshold to `count <= max + 1` and reuses the same race. Running
`scripts/prove.sh --negative` must produce a schedule where both callers
succeed despite a quota of one.
