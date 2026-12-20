# Transport boundaries

Run `scripts/prove.sh proof/transport.exs`. The [source](transport.exs) contains 34 laws.
Each quantified input ranges over Lynx terms unless a requirement narrows it.
Fixtures fix keys, paths and header shapes as indicated below.

## SSE

- Two laws check the complete private `format_sse_chunk/1` clauses lifted from
  `handler/stream.ex`. Every binary suffix, including empty and non-UTF-8
  bytes, passes through unchanged after either `"data: "` or `"event: "`.
  Lean evaluates the prefix matches, including the failed first match for
  event frames. These paths do not reach the opaque encoders or splitters.
- Two more laws check the actual `String.contains?/2` predicate that guards
  the event-name exception. A name beginning with CR or LF triggers the
  rejection branch for every binary suffix. The proof starts after string
  conversion. It excludes breaks at arbitrary later offsets, construction
  of the exception, and rewriting multiline payloads.
- The HEAD check below concerns the response branch only. Stream callbacks,
  chunking, client disconnects and process dictionary cleanup remain outside
  these proofs.

## Handler decisions

These 24 laws compile selected expressions from the checked-out source. They
make no assumption that a handler runs successfully or a response is sent.

- Six dispatch laws preserve clause order, heads and arguments. Each terminal
  call becomes its source alias and function label plus the original arguments.
  The laws check API, user socket and static prefixes with arbitrary tails,
  both exact live reload paths, and page fallback with an extra path element.
  They exclude alias resolution, WebSocket upgrades and static file access.
- The WebSocket initial-state expression uses an input for the cookie read.
  An arbitrary route ID wins a query collision, another query field survives,
  and the supplied path, params and cookies are preserved. A separate check
  distinguishes HEAD from GET at the SSE empty-response branch.
- Three cases check insertion and precedence for `location` and `Location`
  after the normalized name is available. The value and existing fields are
  symbolic. Unicode conversion and a complete header fold remain outside
  scope. The next two guards check location presence across all five listed
  redirects plus 304 and a missing header, and mount error handling for
  399, 400 and 500 with selected empty and populated bodies.
- Layout selection checks `:none` in page and error modes and a tuple
  falling back to the supplied default. The default error page's detail
  predicate is false for every error when development mode is off.
- Three JSON error decisions cover the API prefix independently of headers,
  mixed HTML/JSON accept and HTML-only accept. Five checks use the full
  `final_page?/1` clauses with Plug header access. A 200 HTML GET qualifies,
  and the prefetch header, prefetch purpose, location and JSON response
  fixtures disqualify it. Actual Flash consumption is separate.

## LiveView

Two laws exercise generated callbacks of a real `use Nex.Page` fixture with
an explicit event for a dynamic binding. The zero-argument mount preserves an
existing user value for arbitrary params and session. The event reads the
selected item, ignores an extra field, and updates `:live_action` without
losing the user. Both use a socket-shaped map with tracking disabled.
See [Live page laws](live_page.md) for tracked assignments and isolation.

Four additional laws preserve the actual `Nex.Page.patch/2` clause heads and
guards, recording the selected raise message or assignment arguments at the
terminal call. A URI-shaped struct and a tuple select the plain-map error,
the protected key takes precedence even on a struct, and an ordinary
one-key map reaches assignment. Translating the fallback exception constructor
directly encountered the `ArgumentError.exception/1` and `Kernel.struct!/2`
cycle. These four laws establish the choice of branch only.
