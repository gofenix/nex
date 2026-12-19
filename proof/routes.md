# Route and request proof scope

Run `scripts/prove.sh proof/routes.exs`. Each law states its input domain in [routes.exs](routes.exs).

## Public entry points

- `Nex.Page.request/1` preserves both supplied path and query for any two values and constructs a GET request without body, headers, cookies or private state. A session containing only an arbitrary value under the unrelated string key `cookie` yields the default request.
- `Nex.Middleware.run/1` preserves a minimal map carrying the Plug.Conn struct tag, halted flag and any response body. This checks the halt branch without invoking any plug.
- `Nex.Signature.helper?/1` distinguishes the request names from every other atom for one argument with empty metadata and nil context. This does not establish action registration or guard coverage.
- `Nex.RouteDiscovery` checks the exact API method list, four filename examples and a static mismatch independent of the application and prefix.

## Private clauses extracted from source

The proof modules compile the selected Elixir clauses and priority attribute directly from the checkout. These checks cover their behavior in isolation.

- For a single segment with any value, the actual sort keys rank static before dynamic before required and optional catch-all segments. The matcher captures an arbitrary dynamic value, rejects duplicate parameter names in a two-segment pattern, requires a nonempty path for a required catch-all, captures any nonempty list and accepts the optional empty example. Cache keys cover the four families with arbitrary payloads.
- Query merge preserves any query when the path map is empty. For singleton maps sharing the key `id`, any binary path value wins over any query value. Body handling covers an unfetched placeholder, a nonempty singleton map with arbitrary value, and an empty map on seven HTTP methods.
- Static mode never expires. Prefix reservations for API, WebSocket and static files apply regardless of the remaining path. Fixed checks cover reload paths and representative asset extensions.

## Limits

The sort law does not prove multi-segment ordering, traversal of the filesystem or actual runtime dispatch. The higher-order proofs supply a depth threshold and prove the result for every larger evaluation depth. The list matcher failure path avoids the protocol cycle in `Enum.join/2`. Parsing and merging arbitrary Plug requests, HTTP verbs outside the stated domain, cache invalidation, manifest loading, dynamic module discovery, ISR timing and rendered navigation remain outside these laws.
