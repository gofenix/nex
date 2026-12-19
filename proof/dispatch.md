# HTTP dispatch and expiry proof scope

Run `scripts/prove.sh proof/dispatch.exs`. These laws extract private clauses or expression trees from the checkout. The extraction expects exactly one matching assignment per fragment. A source shape change can require a proof update.

- The `method_atom/1` generator and its fallback are compiled together. Fixed cases check all seven uppercase verbs plus `TRACE` and lowercase `get` as unknown inputs.
- The method assignment in `Nex.Handler.Api.handle_endpoint/5` selects GET for HEAD with GET alone, preserves an explicit HEAD handler, and leaves POST unchanged in the given example. This does not prove the selected handler exists.
- The `allowed` filter from that function is checked for four method lists, including implicit OPTIONS, HEAD implied by GET, deduplication and output order. String formatting and the response itself are outside the proof.
- Both page and API request cleanup assignments remove `_nex_page_id` while preserving the other field, for all values of the two fields in the specified map shape. The proofs do not execute the surrounding handlers or plugs.
- In the revalidation clause of `Nex.Static.expired?/2`, a clock parameter replaces the single read of system milliseconds. For any integer generation timestamp with a 60-second interval, the entry is fresh one millisecond before its deadline and expired exactly at it. No assumption about timer scheduling or clock monotonicity is implied.

For the higher-order method-selection and Allow cases, the proof covers all evaluation depths at least 24. This is an evaluator bound, not a guarantee about arbitrary method lists.
