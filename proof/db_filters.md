# NexBase filters, ordering and projections

Run `scripts/prove.sh proof/db_filters.exs`. The [laws](db_filters.exs) use
compiled NexBase builders and lift private functions from the
[production module](../nex_base/lib/nex_base.ex). They verify query data,
SQL text and ordered parameters. SQL execution is tested separately.

## Builder contracts

- Appending a singleton `match` map preserves an existing equality. The keys
  and values in the first equality and the second value are arbitrary.
- Atom aliases normalize to containment, full-text and comparison tags.
  Two-element LIKE and ILIKE lists preserve order in separate OR groups for
  any-of and in flat lists for all-of. Negated null and membership builders
  preserve their column and values.
- A referenced OR group keeps its metadata. **Public `or_filter(q, [])`
  leaves the query unchanged**, including an arbitrary prior group field.
  This differs from the internal `or_filters: [[]]` case, where the compiler
  receives an actual empty disjunction and emits `WHERE 1 = 0`.
- Plain, phrase and web search builders preserve the search term and select
  the requested or default configuration. List selection with head and count
  preserves the explicit connection name and binds the specified schema and
  table. Sort options retain their order and reference metadata.

## SQL contracts

For five arbitrary parameter values, the public IN, negation and referenced
OR builders produce the expected PostgreSQL predicate, parentheses, slots
`$1` through `$5` and value order. The equivalent UPDATE shape starts at
`$3` after two assignment slots. A separate equality and OR shape yields
the same read and delete predicate. The internal reverse accumulator retains
a prior value across membership and comparison clauses and advances to
the next unused index.

For an arbitrary pair of membership values, PostgreSQL uses two consecutive
slots from a fixed start. SQLite advances by two from **any integer** start.
NULL predicates consume no slot. The SQLite boolean delete case binds one
and zero. Generic PostgreSQL full-text search binds the English configuration
once, reuses that slot and binds the arbitrary search term separately.

Ordering checks include empty order, reference metadata and both null
placements. The projection example extracts the two-part alias branch after
splitting and trimming. It checks both supported spellings of `count(*)` and
a quoted label containing a double quote.

## Boundaries

The law shapes, operator chains, column names in SQL and list lengths are
fixed. Quantification over values includes terms a driver might reject.
The lifted clauses omit SQLite's recursive `:cs` fallback, which none of
these laws calls. Cutoffs exclude dynamic atom conversion, general protocols,
exception paths, string parsing and noncanonical direction conversion.
No law establishes correctness for arbitrary SQL, joins, arbitrary filter
trees, tokenization, configurations or database result sets. The
[adapter tests](../nex_base/test/nex_base/filter_scope_test.exs) exercise
string aliases, full-text search, projections and read/write target
agreement on SQLite and on PostgreSQL when configured.
