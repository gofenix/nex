# Request pattern and guard audit

Run `scripts/prove.sh proof/signature_audit.exs` to check eight variable
laws in two groups. The [proofs](signature_audit.exs) compile the private
binding, field, outcome and guard helper clauses from `Nex.Signature`.

The field harness supplies one field of a POST request with empty bindings
and a true guard. A body requiring a name, a query requiring one arbitrary
key and a literal binary path can match only part of the input domain.
The classifier returns `:unknown` in these cases. An empty map pattern
accepts the headers map, while an unknown top-level field fails even with
a wildcard. The field proofs range over evaluation depths from eight onward
and do not reach the generic enumeration cutoff.

The guard laws check short-circuit outcomes for arbitrary right-hand
results. An invalid left operand aborts both boolean operators. A true
alternative guard can still succeed, and negating a failed guard does
not make the clause match.

These laws do not execute source parsing, arbitrary macros, clause grouping,
the CLI or HTTP dispatch. Separate checker tests exercise complete fixture
modules, including fallback clauses, repeated bindings and request aliases.
