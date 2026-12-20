# Runtime decisions

Run `scripts/prove.sh proof/runtime.exs` with the pinned Lynx checkout and Lean toolchain.

[The suite](runtime.exs) reads Elixir syntax from the framework at compilation time.
It extracts expressions and clause heads, supplies external results as arguments and
uses tags for selected effects. Each law quantifies over its arguments. Fixed methods,
keys, payload shapes and representative strings limit what each law establishes.
The extraction itself is outside Lean. The exception and formatting cutoffs avoid
unreachable branches of Access on the concrete cookie maps.

| Source under `framework/lib/nex` | Checked decision and boundary |
| --- | --- |
| `application.ex` | No law. Startup unconditionally delegates to OTP with a fixed child and strategy. There is no input-dependent decision to extract. |
| `endpoint.ex` | The asset heads select HEAD for the bootstrap with arbitrary extra data. POST with any name and three-segment paths under nex pass through. The selected branch returns a tag instead of sending a response. Socket session map operations overwrite and strip the bridge cookie while preserving a sibling field. No origin parsing, session store, signing, encryption or file delivery. |
| `router.ex` | The rescue list includes the five parser/query exceptions and excludes ArgumentError. The extracted error call passes the connection, status, supplied phrase and nil details to the renderer. The pipeline shape requires halt. No parser, exception dispatch, status lookup, rendering or halt execution. |
| `supervisor.ex` | The validation condition distinguishes Mnesia from local and one named node. Missing endpoint configuration selects an empty write and an existing HTTP configuration with arbitrary options skips it. No writes, table creation, validation or child startup. |
| `config.ex` | The app-module cache returns arbitrary cached data for a matching sample key and misses after a key change. No persistent storage, normalization, option validation or environment mutation. |
| `middleware.ex` | A two-plug cache hit preserves the initialized value. Reversing the keys yields a miss. No initialization, cache writes or invocation. |
| `env.ex` | Integer parse outcomes with empty suffix, space suffix and error, selected boolean spellings and missing defaults, and the system fallback for nil or any binary. No integer parser, Mix lookup, process environment or dotenv I/O. |
| `test.ex` | Default CSRF selection excludes GET for any path and POST under a two-segment API path. PUT, PATCH and DELETE select it under pages. No overrides, token generation or request execution. |
| `utils.ex` | Given atom resolution and loading results, successful loading preserves the module and either failure returns error. No atom creation, module loading, normalization or random generation. |
| `server.ex` | Development and production host defaults and the listener list for arbitrary parsed IP and port, including endpoint and read timeout. No option precedence, address parsing, binding or server execution. |
