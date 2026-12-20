# Request state

Run `scripts/prove.sh proof/request_state.exs` with the repository's pinned Lynx and Lean versions.
The suite compiles private clauses or expressions from the framework source at load time.
Each law quantifies over its arguments. Fixed header lists and process dictionary entries
describe specific request shapes.

## Input selection

The original CSRF submission and parameter helpers select a nonempty request header
over any body. An empty header or absent header map falls back to the body field.
A false header survives selection on a Nex request but falls back to parameters on
the Plug path. The Plug examples cover an unrelated leading header, duplicate matches,
an empty first match followed by a nonempty one, and unfetched parameters. These
laws stop before validation and do not exercise the public fast path.

The configured session length guard rejects binary inputs through 31 bytes and
does not trigger from 32 bytes onward. Only the guard is evaluated. Environment
lookup, defaults, exception construction and cryptographic operations are outside
the proof. The session decoder case takes an already computed result. It retains
every binary success payload, discards nonbinary successes and maps errors to nil.

## Response decisions and cleanup

The cookie queue's max-age expression forces zero on deletion, takes the first
supplied age on a write and yields nil for a domain-only option list. This covers
the field calculation before queue insertion and response serialization.
The lifecycle skip condition accepts nil and the empty list. Any list with a
head reaches the apply branch, independently of its contents.

The session persistence condition takes the dirty lookup result as an input.
A missing ID short-circuits the condition. For binary IDs, clean and dirty flags
respectively suppress and enable persistence. No persistence side effect runs.

The final-page clauses take the four header lookup results as connection fields.
The examples cover HTML with a charset, a prefetch purpose, a location, a leading
JSON type, POST and a GET with status 500. These laws concern eligibility only.

The cleanup scenario starts after the flash, persistence and cookie decisions.
It runs the remaining lifecycle calls in a child and then in its parent. Both
requests clear six seeded page, cookie, session and flash entries, preserve an
unrelated entry and return the response marker. The parent's page ID and queued
cookie survive the child's cleanup. This finite scenario does not establish
callback registration, execution after exceptions or cleanup of other keys.
