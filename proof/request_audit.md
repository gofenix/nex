# HTTP callback clause attribution

The four parameterized laws in one group compile the private
`Nex.Handler.unmatched?/4` clauses from production source, resolving
`__MODULE__` to the original handler module. With a concrete callback and
request, frame metadata and the rest of the stack may vary arbitrarily.

* A clause miss on the dispatched function and original request directly
  above `Nex.Handler.invoke/3` qualifies for a bad request.
* A helper miss, a tail call with a changed request, and a nested call with
  an intervening frame do not qualify.

These laws check attribution given a stack. They do not prove BEAM stack
construction, exception handling, or HTTP output. Missing argument detail or
a truncated caller frame falls back to a server error. Identical stack
prefixes and argument values cannot distinguish two different histories.

`framework/test/nex/request_mismatch_test.exs` checks the actual Plug path
for dynamic SSR mount, page actions and API callbacks, including CSRF,
successful requests, nested application failures and development error
rendering. Static generation and LiveView callbacks are outside this scope.
