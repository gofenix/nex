# Serialized session and flash consumption

Run `scripts/prove.sh proof/consumption.exs`. The [six laws](consumption.exs) use the private callbacks extracted from this checkout. Each successive callback receives the data written by the previous one. This assumes serialized writes.

- **Session pop.** Given arbitrary notice, user and fallback values, popping the notice returns its value, preserves the user field and removes the notice. The second pop keeps the data and returns the fallback. A separate missing-key law checks the keep branch.
- **Session update.** A callback wrapping its argument in `{:seen, argument}` receives the existing value when present, otherwise the supplied default. Its result becomes both the stored and returned value. The other field survives.
- **Flash removal.** The proof supplies the key list after the comprehension in `Flash.remove/1`. With no selected keys the callback requests no write. Selecting the sole `:info` message returns it and removes both internal maps while preserving the user field. Applying the callback again with an empty selection returns an empty map and requests no write. This checks the full-selection branch used by `:all` on that input. Lean unfolds the equation of `Map.drop/2` on the concrete list of internal keys. The proof does not assume termination for arbitrary enumerables.

The [eligibility laws](state.md) check the selection predicate separately. These proofs do not cover iteration, partial selection, session creation, cookie persistence, concurrent consumption, retries or storage transactions.
