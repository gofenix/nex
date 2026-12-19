# LiveView callbacks and cached HTML

Run `scripts/prove.sh proof/live_page.exs`. The [laws](live_page.exs) compile two
fixtures using `use Nex.Page`. They call the generated callbacks, including
`Nex.Page.patch/2` and Phoenix's real assign functions on successful paths.
The socket inputs are maps with the LiveView socket tag and an assigns field.

- The form and button fixture registers exactly `copy` and `save`. The
  component-targeted `helper` binding leaves every socket unchanged for all
  parameters, even though the page exports a matching helper. The second
  fixture has no bindings and preserves every socket for every event name
  and payload.
- The generated mount passes any path and query from the session to the
  fixture. The two-argument form handler receives the complete arbitrary
  payload and separate user state, and the patch retains that user value.
  The one-argument copy handler sees only the user value when given the
  four internal assigns and that user field.
- Singleton patches preserve an existing change marker, skip a repeated
  scalar value and remember the original tuple when replacing it. The
  latter checks any payload inside that tuple.
- The extracted private `Nex.Static.fill/4` produces the expected nested
  output for arbitrary replacements in one fixed HTML string with two slots.
  This assumes correct offsets and excludes slot discovery and cache I/O.

The proofs with a depth parameter hold for every evaluation depth from 32
onward. The singleton map enumeration lemma avoids assuming a map traversal
order. The event list is one compile-time example. These checks do not prove
the tokenizer for arbitrary HEEx, arbitrary application code, multi-key
patches, invalid patch errors, connected-session recovery, or browser behavior.
