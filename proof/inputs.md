# Input decisions

Run `scripts/prove.sh proof/inputs.exs` with Lean 4.36.0 and the pinned Lynx checkout.
The [laws](inputs.exs) compile selected clauses and expressions from the current
framework source. Message parameters stand for already rendered values. The
proofs check the branch and error payload without assuming that rendering
succeeds.

## Validator

- Every integer satisfies the required and number rules. Every singleton map
  satisfies required and fails the string, number and boolean checks with their
  respective messages.
- For arbitrary integer values and bounds, minimum and maximum accept equality
  and the entire permitted side. A violation returns the supplied error message.
  These laws retain the original comparisons and the private rejection helper.
- A nil value skips format checking for any pattern and message. A custom
  validator returning a singleton map or a nonempty cons cell produces the
  generic invalid error.

These local laws exclude schema traversal, regex execution, callback execution,
string length and floating-point comparisons.

## Upload

The size laws replace the file stat call with its result and the interpolated
message with a parameter. For a successful stat containing just an integer size,
the size check rejects exactly when that size exceeds the integer limit.
With a configured limit, every stat error returns
`{:error, "Cannot determine file size"}` regardless of the reason. The law checks
the literal error message from the production branch. Without a limit,
`validate/2` skips the size check, as covered by the public tests.

The original allowlist helper accepts a disabled list and a singleton containing
the tested value. An empty list rejects every value. A singleton integer list rejects
every other integer. Rejection laws abstract
the interpolated error text, including the join. The non-list Enumerable
protocol path is opaque. These checks exclude disk I/O, extension normalization
and the complete public validation pipeline.

## Helpers

For all integer counts and arbitrary word choices, the conditional inside
`pluralize/3` selects the singular exactly at one and the plural otherwise.
The complete interpolation depends on the opaque String.Chars protocol.

The public `format_number/1` preserves every binary input byte for byte.
The recursive definition uses Lean's `partial_fixpoint`. This law only covers
the binary fallback. It leaves rounding and scaled numeric output open.
