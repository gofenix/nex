# NexBase pagination and scoped writes

Run `scripts/prove.sh proof/query_scope.exs`. These [seven laws](query_scope.exs)
call the compiled NexBase builders. Their helper functions only read fields
from the resulting query.

## Read scope

For arbitrary integer bounds, including negative and reversed bounds,
`range/3` preserves the table, connection, schema, filters, negated filters,
OR groups, sort order, projection, operation, payload and maximum affected
row count. Each field is an independent variable. These laws describe
preservation even for terms that would be invalid inputs to the SQL driver.
The [composition suite](composition.md) separately checks the exact limit
and offset formulas.

With no reference option, the two existing reference fields survive
independently for every pair of bounds. A second law builds distinct
reference slots through `limit/3` and `offset/3` before applying a fixed
range. An explicit binary `referenced_table` replaces both prior references
and takes precedence over any `foreign_table` value. A binary
`foreign_table` alone also sets both slots. These two precedence cases use
fixed bounds and option order. They check metadata, without asserting
that SQL joins or nested resource pagination are implemented.

## Composed writes

An equality filter, descending sort, page, counted update and projection
preserve the supplied target, connection, schema, key, sort field, cap and
payload. A reversed page followed by delete and projection retains arbitrary
filters and order, as well as the target, connection, schema and cap. Both
builders keep their page metadata and request returned rows. The stored
limit and offset describe the query struct. Only `max_affected/2` caps writes.

These proofs exclude SQL generation, transactions and database execution.
The [pagination integration test](../nex_base/test/nex_base/pagination_scope_test.exs)
runs a filtered and sorted query against SQLite and, with
`NEX_BASE_TEST_POSTGRES_URL`, PostgreSQL. It checks ties, partial pages,
empty pages and exact counts before pagination.
