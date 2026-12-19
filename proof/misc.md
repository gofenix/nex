# Installer, helper and input proof scope

Run `scripts/prove.sh proof/misc.exs`. The [laws](misc.exs) check both public entry points and private clauses extracted at compile time.

- Three supported starter inputs and both labels are checked through the installer modules. The test excludes invalid input, generated files and installation side effects.
- Missing uploads return the same error for every options term. This does not cover file contents, validation of existing uploads or disk I/O.
- A nil string truncates to an empty string for any length and options. Nil date and number inputs produce the expected defaults. The recursive formatting functions use Lean's `partial_fixpoint` translation with proofs of successful return on these branches only. Nonempty string formatting and protocol dispatch, including pluralization, are outside this proof.
- The extracted validator helpers accept any success payload, preserve arbitrary custom error messages and check both boolean outcomes for arbitrary rejection messages. This covers the local result handlers only. Rule iteration, regex execution and user-provided validators remain unverified.
- The extracted server host parser maps localhost to IPv4 loopback. The proof excludes address parsing by the Erlang runtime and opening a socket.

Fixed examples are intentionally marked by Lynx's zero-argument law warnings. Only parameterized laws generalize over arbitrary inputs.
