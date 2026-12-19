# NexBase

Build PostgreSQL and SQLite queries with Elixir pipelines. NexBase uses Ecto SQL underneath and works independently of the Nex web framework.

## Install

The Nex SaaS starter already includes NexBase. In other projects, add this entry to `deps/0` in `mix.exs`.

```elixir
{:nex_base, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "nex_base"}
```

Postgrex is included. For SQLite, also add `{:ecto_sqlite3, "~> 0.17"}`. Run `mix deps.get` and commit `mix.lock` to pin the Git revision and third-party dependencies from Hex.

## Try SQLite in memory

Start a fresh `iex -S mix` session. Keep the pool at one connection because each in-memory SQLite connection has its own database.

```elixir
NexBase.init(url: "sqlite::memory:", pool_size: 1, start: true)
NexBase.query!("CREATE TABLE notes (id INTEGER PRIMARY KEY, title TEXT NOT NULL)")

{:ok, _} =
  NexBase.from("notes")
  |> NexBase.insert(%{title: "Read Elixir docs"})
  |> NexBase.run()

{:ok, note} =
  NexBase.from("notes")
  |> NexBase.eq(:id, 1)
  |> NexBase.single()
  |> NexBase.run()

note["title"]
# "Read Elixir docs"
```

The database disappears when the connection closes. For a persistent example, see the [Notes application](https://github.com/gofenix/nex/tree/main/examples/notes).

## Supervise a connection

In an application's `start/2`, let the supervisor start the repo. Set `DATABASE_URL` to a PostgreSQL connection URL or a file URL such as `sqlite:///var/lib/my_app/notes.db`. The directory must exist and be writable by the application.

```elixir
conn = NexBase.init(url: System.fetch_env!("DATABASE_URL"))
Supervisor.start_link([{NexBase.Repo, conn}], strategy: :one_for_one)
```

The first connection becomes the default. To use multiple databases, initialize and supervise each connection once at startup. Pass the desired connection to `NexBase.from(conn, "notes")` or `NexBase.sql(conn, sql, params)`.

- `pool_size` defaults to 10. Use `start: true` for stand-alone scripts.
- The PostgreSQL option `ssl: true` sets `verify: :verify_none`. It provides encryption without verifying the server certificate.

## Raw SQL

Pass values separately. SQLite accepts `?` parameters and PostgreSQL accepts numbered placeholders like `$1`.

```elixir
{:ok, rows} = NexBase.sql("SELECT title FROM notes WHERE id = ?", [1])
```

`sql` returns rows as maps with string keys. `query` wraps the driver result in an `{:ok, result}` or `{:error, reason}` tuple. `query!` raises on failure.

### Query Builder

| Function | Description | Example |
|----------|-------------|---------|
| `from(table)` | Start a query | `NexBase.from("users")` |
| `select(q, cols)` | Select columns | `\|> NexBase.select([:id, :name])` |
| `eq(q, col, val)` | Equal | `\|> NexBase.eq(:status, "active")` |
| `neq(q, col, val)` | Not equal | `\|> NexBase.neq(:role, "admin")` |
| `gt(q, col, val)` | Greater than | `\|> NexBase.gt(:age, 18)` |
| `gte(q, col, val)` | Greater or equal | `\|> NexBase.gte(:score, 90)` |
| `lt(q, col, val)` | Less than | `\|> NexBase.lt(:price, 100)` |
| `lte(q, col, val)` | Less or equal | `\|> NexBase.lte(:qty, 50)` |
| `like(q, col, pat)` | SQL LIKE (adapter-dependent) | `\|> NexBase.like(:name, "%john%")` |
| `ilike(q, col, pat)` | ILIKE (case-insensitive) | `\|> NexBase.ilike(:email, "%@gmail%")` |
| `in_list(q, col, vals)` | IN list | `\|> NexBase.in_list(:id, [1, 2, 3])` |
| `is(q, col, val)` | IS NULL / IS TRUE | `\|> NexBase.is(:deleted_at, nil)` |
| `order(q, col, dir)` | ORDER BY | `\|> NexBase.order(:created_at, :desc)` |
| `limit(q, n)` | LIMIT | `\|> NexBase.limit(10)` |
| `offset(q, n)` | OFFSET | `\|> NexBase.offset(20)` |
| `range(q, from, to)` | Inclusive row range | `\|> NexBase.range(0, 9)` |
| `single(q)` | Require exactly one row and unwrap it | `\|> NexBase.single()` |
| `maybe_single(q)` | Unwrap one row or return `nil` for an empty page | `\|> NexBase.maybe_single()` |

Both helpers reject multiple rows. An unbounded SELECT fetches up to two
rows to detect a second match. Explicit limits and ranges scope this check.
For example, `order(:id) |> limit(1) |> single()` requests the first row.
A counted result keeps the total before pagination, even on an empty page.
SQLite uses an exact count for all count modes.

### Mutations

| Function | Description | Example |
|----------|-------------|---------|
| `insert(q, data)` | Insert row(s) | `\|> NexBase.insert(%{name: "Alice"})` |
| `update(q, data)` | Update matching rows | `\|> NexBase.update(%{name: "Bob"})` |
| `delete(q)` | Delete matching rows | `\|> NexBase.delete()` |
| `upsert(q, data)` | Insert or replace | `\|> NexBase.upsert(%{id: 1, name: "Alice"})` |

`max_affected(n)` caps UPDATE and DELETE at `n` matching rows, including
when returning rows. SQLite requires an accessible rowid for this cap.

### Execution

| Function | Description |
|----------|-------------|
| `run(q)` | Execute query, returns `{:ok, result}` or `{:error, reason}` |
| `sql(sql, params)` | Raw SQL, returns `{:ok, [%{"col" => val}]}` |
| `query(sql, params)` | Raw SQL, returns a tagged driver result |
| `query!(sql, params)` | Raw SQL, raises on error |
| `rpc(func, params)` | Call a stored procedure (PostgreSQL only) |

## Testing

Run `mix test --warnings-as-errors` from `nex_base/`. To include the
PostgreSQL partition tests, set `NEX_BASE_TEST_POSTGRES_URL` to an isolated,
disposable local database. The tests create temporary partitioned tables
and exercise UPDATE and DELETE limits. CI uses a fresh PostgreSQL 17 service.

```sh
NEX_BASE_TEST_POSTGRES_URL=postgres://nex_test:nex_test@127.0.0.1:5432/nex_base_test \
  mix test --warnings-as-errors
```

[Source](https://github.com/gofenix/nex/tree/main/nex_base) · [MIT license](https://github.com/gofenix/nex/blob/main/nex_base/LICENSE)
