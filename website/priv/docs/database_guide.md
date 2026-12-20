# Database Integration (NexBase)

NexBase is Nex's companion database package. It provides a fluent query builder and raw SQL execution for PostgreSQL and SQLite — without requiring you to define a custom `Repo` module.

## 1. Installation

The SaaS starter includes NexBase. For other apps, add this dependency to `mix.exs`.

```elixir
{:nex_base, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "nex_base"}
```

Run `mix deps.get` and commit `mix.lock` to pin the Git revision and third-party Hex packages.

## 2. Application Startup

Initialize NexBase in your `Application.start/2`:

```elixir
defmodule MyApp.Application do
  use Application

  def start(_type, _args) do
    Nex.Env.init()
    conn = NexBase.init(url: Nex.Env.get(:database_url))

    children = [{NexBase.Repo, conn}]
    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
  end
end
```

Your `.env` file:
```bash
DATABASE_URL=postgresql://user:pass@localhost:5432/mydb
```

For SQLite, add `{:ecto_sqlite3, "~> 0.17"}` to the dependency list, create the data directory and use `DATABASE_URL=sqlite://data/mydb.db`. The project in `examples/notes` creates its own database and tables on startup. The [online demo](/examples/notes) keeps edits in memory.

## 3. Query Builder

Use `NexBase.from("users")` for the default connection or `NexBase.from(conn, "users")` for a specific database. A SELECT returns a list of string-keyed maps, even when the column list uses atoms. Use `single()` to require one row or `maybe_single()` to allow zero rows and return `nil`. Both reject multiple rows in the requested page.

`one!()` and `maybe_one()` execute a row fetch immediately. They keep the filters,
ordering and requested page. They ignore CSV, GeoJSON, EXPLAIN, head-only and
count options to return a row map. Both raise on multiple matches. Only
`maybe_one()` returns `nil` on an empty page.

### SELECT

```elixir
# All rows
{:ok, users} = NexBase.from("users") |> NexBase.run()

# With filters
{:ok, active} = NexBase.from("users")
  |> NexBase.eq(:active, true)
  |> NexBase.order(:created_at, :desc)
  |> NexBase.limit(20)
  |> NexBase.run()

# Single row
{:ok, user} = NexBase.from("users")
  |> NexBase.eq(:id, id)
  |> NexBase.single()
  |> NexBase.run()

# Select specific columns and read a field with row["email"]
{:ok, rows} = NexBase.from("users")
  |> NexBase.select([:id, :name, :email])
  |> NexBase.run()
```

### Pagination

`range(first, last)` uses zero-based, inclusive bounds. Choose a stable ordering with a unique tie-breaker. An exact count includes every filtered row before pagination.

```elixir
{:ok, page, total} =
  NexBase.from("users")
  |> NexBase.eq(:active, true)
  |> NexBase.order(:created_at, :desc)
  |> NexBase.order(:id, :asc)
  |> NexBase.range(20, 39)
  |> NexBase.count(:exact)
  |> NexBase.run()
```

### INSERT

A write returns `{:ok, %{count: n}}`. Call `select()` **after** the write builder to request returned rows. A nonempty result then includes `data`, a list of maps. Returned columns use existing atom keys when available and otherwise keep their string names. An empty result normally has only `count: 0`. Add `single()` or `maybe_single()` after `select()` to apply cardinality checks and unwrap the row.

```elixir
{:ok, %{count: 1, data: [new_user]}} = NexBase.from("users")
  |> NexBase.insert(%{name: "Alice", email: "alice@example.com"})
  |> NexBase.select()
  |> NexBase.run()
```

### UPDATE

```elixir
{:ok, %{count: 1, data: [updated]}} = NexBase.from("users")
  |> NexBase.eq(:id, id)
  |> NexBase.update(%{name: "Bob"})
  |> NexBase.select()
  |> NexBase.run()
```

### DELETE

```elixir
{:ok, _} = NexBase.from("users")
  |> NexBase.eq(:id, id)
  |> NexBase.delete()
  |> NexBase.run()
```

Use `max_affected(n)` to cap an UPDATE or DELETE. Read pagination with `range`, `limit` or `offset` does not restrict which rows a write changes. Always filter writes explicitly.

### IN queries

```elixir
{:ok, rows} = NexBase.from("posts")
  |> NexBase.filter_in(:user_id, [1, 2, 3])
  |> NexBase.run()
```

## 4. Raw SQL

Use `NexBase.sql/2` for JOINs and complex queries. On success it returns a list of string-keyed maps.

```elixir
# Returns {:ok, [%{"col" => val, ...}]}
{:ok, rows} = NexBase.sql("""
  SELECT p.title, u.name AS author
  FROM posts p
  JOIN users u ON u.id = p.user_id
  WHERE p.published = true
  ORDER BY p.created_at DESC
  LIMIT $1
""", [10])
```

Bind values with `$1`, `$2`, and so on. SQLite also accepts `?` and `?1`. Numbered placeholders can repeat or appear out of order. Text inside quotes and comments stays literal. Do not interpolate user input into SQL. Choose table and column names from a trusted list.

```elixir
{:ok, [%{"first" => "b", "second" => "a", "again" => "b"}]} =
  NexBase.sql("SELECT CAST($2 AS text) AS first, CAST($1 AS text) AS second, CAST($2 AS text) AS again", ["a", "b"])
```

If SQLite returns values without column names, `sql` returns an error instead
of dropping values. This can happen for `RETURNING` writes or even reads whose
text contains uppercase SQL verbs that the driver treats as writes. SQLite
statements containing `RETURNING` run inside a transaction. Missing metadata
then rolls back the write and any surrounding transaction, even if the caller
ignores the error.

Use `NexBase.query/2` for the driver result or `NexBase.query!/2` to raise on errors. Each raw SQL helper accepts an explicit connection as its first argument when called with three arguments.

## 5. Transactions

Pass a zero-argument function to `NexBase.transaction/2`. Returning `{:error, reason}` rolls back the writes and returns the error. Exceptions roll back and propagate. Every other return value commits as `{:ok, value}`, so return a plain value to avoid wrapping a success tuple twice.

```elixir
NexBase.transaction(fn ->
  with {:ok, %{count: 1}} <-
         NexBase.from("users")
         |> NexBase.eq(:id, user_id)
         |> NexBase.update(%{active: true})
         |> NexBase.run() do
    :activated
  else
    {:ok, _} -> {:error, :not_found}
    {:error, reason} -> {:error, reason}
  end
end, conn: conn)
```

Calls in the same process inherit the transaction's connection unless you pass another connection explicitly. An explicit write to another database is outside this transaction. To preview one query and discard its changes, use `NexBase.rollback/1` before `NexBase.run/1`.
