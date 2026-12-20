# Response and socket laws

Run `scripts/prove.sh proof/responses.exs`. The precise domains and assumptions appear in [the source](responses.exs).

## Direct checks

- Text defaults, HTML and empty response overrides, redirect defaults and a 307 override with an existing location and unrelated header. Bodies and destinations are symbolic. The proofs compare the constructed response structs before Plug sends them.
- For every integer code, status construction agrees with the text constructor. Updating a default text response preserves the body and agrees with constructing it at that status. Raw JSON preserves every binary. JSON checks a singleton list with any element, before encoding.
- The WebSocket adapter forwards broadcasts, ignores an unrelated atom and ignores binary frames. A handler compiled with `use Nex.WebSocket` checks generated connect, disconnect and initial state defaults. Live reload pushes the reload frame for any path and preserves state on incoming pairs and a different tagged message. Termination returns `:ok`.
- Restoring a session with just one unrelated key succeeds. Page identification chooses the first header in a two-header fixture over an arbitrary body value.
- In a concrete parent/child execution, the child receives no inherited cookies, writes its own and reports back. The parent retains its cookies. Clearing the parent's request state removes both incoming cookies and a seeded pending queue.

## Private clauses

Selected private clauses are compiled as public functions inside the proof module. Their bodies come directly from the checked-out source. Flash eligibility rejects a POST with arbitrary status and a GET redirect with arbitrary response headers. Encoding checks nil HTML, false text, the 404 message, empty headers and passthrough of any pre-encoded JSON binary. SSE checks binary data encoding and raw binary passthrough for every binary. Two concrete frames check the legacy data and event prefix passthrough clauses. The [transport proofs](transport.md) generalize both prefixes to every binary suffix and check the rejection predicate for event names starting with CR or LF.

The SSE laws in this file leave splitting, joining, name validation and exception construction opaque. The stream tests check actual response bytes for mixed line endings, empty and trailing lines, and rejection of multiline event names.

## Limits

The normalizing header paths in `Nex.header/3` and `normalize_header/2` reached Lean recursion limits in translated Unicode case handling with this toolchain. The [transport proofs](transport.md) check key precedence given a normalized name. No claim here covers complete nonempty header normalization, user handlers, Plug I/O, LiveView rendering, cookie serialization, real PubSub delivery, stream execution or arbitrary JSON encoding.
