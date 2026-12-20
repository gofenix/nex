# Route, method and cache contracts

Run `scripts/prove.sh proof/route_contracts.exs`. The [28 laws](route_contracts.exs)
in nine groups compile the selected clauses and expressions from this checkout.
The source selection and Elixir-to-Lean translation are outside the kernel.

- **Overlap and priority.** For arbitrary labels, an exact dynamic/static
  pattern sorts before its extension by an optional catch-all, which beats a
  pair of dynamics, which beats a leading catch-all. Changing the labels alone
  cannot break a tie on the tested three-segment shapes. An edit path captures
  the initial ID and the whole nonempty suffix. Reusing that ID as an optional
  catch-all key fails for every remaining suffix. These laws concern sort keys
  and the matcher, not filesystem enumeration or arbitrary pattern lengths.
- **Parsed input.** The actual repeated-query reducer restores a group's
  values in their given order for a scalar field, preserves a nested map,
  ignores a singleton group, and lets any binary path ID override the restored
  list without disturbing the sibling tag. A list wrapped in the `_json` body
  map survives for every method. An unwrapped nonempty list, an unfetched
  body, and an empty DELETE map yield no body. URI decoding, Plug parsing,
  grouping and the order of incoming bytes are outside this proof.
- **Static inputs.** The request expression in `generate!/3` preserves any
  path and parameters, with GET and empty request context. The case arms of
  `latest/2` choose any refreshed entry over the build, or the build on a miss.
  ETS lookup is supplied as an input.
- **Manifest and reloader.** The two function heads and escaped value names
  in the build task's generated module are lifted with both route inventories
  as arguments. Each returns its own inventory. The two event filters classify
  all four removal events as changes and removals regardless of the suffix.
  Create, modify and move-in events trigger changes and the list of those three
  contains no removal. Loading BEAM files, watcher delivery and invalidation
  side effects are outside the proof.
- **API callback selection.** Explicit HEAD in either of two leading positions
  wins for any suffix. The other six verbs are unaffected by any inventory.
- **Request coverage.** A required body key with arbitrary name and metadata
  gives `:unknown` in `match_guard/2`. The production per-method reducer from
  `coverage/2` keeps the incoming status when a wildcard fallback is present.
  A GET-only equality guard rejects HEAD regardless of prior status. These checks
  isolate a single reduction step.
- **Public method coverage.** The actual `Nex.Signature.coverage/2` traverses
  POST, PUT, PATCH and DELETE with the partial clause and a fallback, returning
  `:ok`. A GET-only guard fails when both GET and HEAD are required. With only
  the partial clause, POST and PUT return `{:unknown, clause}` with the original
  metadata and key. This exercises the warning selection through `Enum.at/2`.
  These laws use specific method lists and clause shapes, not arbitrary guards.
- **Cache lifetime.** Replacing just the system clock read with an input,
  revalidation is due exactly when elapsed milliseconds reach 1,000 times
  the interval, for every integer generation time and current time and every
  positive integer interval. Static entries never expire.
- **Method vocabulary.** For any raw input the generated method function
  returns one of seven supported atoms or `:unknown`. Recognition implies
  the input is one of the seven uppercase spellings. The converse for each
  spelling is checked in [dispatch](dispatch.exs).

For higher-order operations the laws hold for all evaluator depths from
the stated thresholds onward. The concrete list paths avoid the generic
Enumerable cutoffs. The coverage reducer never takes the `Enum.at/2` branch
in the two isolated step cases. The public group keeps list enumeration and
indexing intact. Its cutoffs exclude other protocol implementations, stepped
slicing and diagnostic formatting, all unreachable here. No assumptions about IO or execution timing are
needed for these decisions.
