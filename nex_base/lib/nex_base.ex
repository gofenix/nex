defmodule NexBase do
  @moduledoc "A Supabase-inspired query builder for PostgreSQL and SQLite."

  alias Ecto.Adapters.SQL
  alias NexBase.{Conn, Query}
  import Ecto.Query, only: [dynamic: 1, dynamic: 2, where: 2]
  require Ecto.Query

  @doc "Configure a repo with `:url`, `:ssl`, `:pool_size`, or `:start` to start it immediately."
  def init(opts \\ []) do
    url = opts[:url] || System.get_env("DATABASE_URL")
    {adapter, repo} = adapter_repo(url)
    first? = is_nil(Application.get_env(:nex_base, :default_conn))

    name = if first?, do: repo, else: connection_name()
    config = repo_config(adapter, url, opts[:pool_size] || 10, opts)
    conn = %Conn{name: name, adapter: adapter, repo_module: repo, repo_config: config}

    Application.put_env(:nex_base, :repo_config, config)
    Application.put_env(:nex_base, name, config)
    if first?, do: Application.put_env(:nex_base, :default_conn, conn)
    Application.put_env(:nex_base, :adapter, adapter)
    if opts[:start], do: start_conn(conn)
    conn
  end

  defp connection_name, do: :"nex_base_#{:erlang.unique_integer([:positive, :monotonic])}"
  defp adapter_repo(nil), do: {:postgres, NexBase.Repo.Postgres}

  defp adapter_repo(url) when is_binary(url) do
    if String.starts_with?(url, "sqlite"),
      do: {:sqlite, NexBase.Repo.SQLite},
      else: adapter_repo(nil)
  end

  defp repo_config(:postgres, url, size, opts) do
    base = [url: url, pool_size: size, prepare: Keyword.get(opts, :prepare, :unnamed)]
    ssl = [ssl: [verify: :verify_none], queue_target: 10_000, queue_interval: 20_000]
    extra = Keyword.take(opts, [:queue_target, :queue_interval, :timeout, :connect_timeout])
    Keyword.merge(base ++ if(opts[:ssl], do: ssl, else: []), extra)
  end

  defp repo_config(:sqlite, url, size, _opts),
    do: [database: parse_sqlite_url(url), pool_size: size]

  defp parse_sqlite_url("sqlite::memory:"), do: ":memory:"
  defp parse_sqlite_url("sqlite:///" <> path), do: "/" <> path
  defp parse_sqlite_url("sqlite://" <> path), do: path
  defp parse_sqlite_url(path), do: path

  defp start_conn(%Conn{adapter: adapter} = conn) do
    Application.ensure_all_started(if adapter == :sqlite, do: :exqlite, else: :postgrex)
    Application.ensure_all_started(:ecto_sql)

    NexBase.Repo.start_link(conn)
  end

  @doc "Returns the default connection, or raises if none configured."
  def default_conn do
    Application.get_env(:nex_base, :default_conn) ||
      raise "NexBase not initialized. Call NexBase.init/1 first."
  end

  @doc "Returns the adapter for a connection (`:postgres` or `:sqlite`)."
  def adapter(%Conn{adapter: adapter}), do: adapter
  def adapter, do: default_conn().adapter

  @doc "Start a table query with an explicit or default connection."
  def from(%Conn{} = conn, table) when is_binary(table), do: %Query{table: table, conn: conn}
  def from(table) when is_binary(table), do: %Query{table: table}

  @doc "Select columns or aliases, enabling RETURNING for writes."
  def select(query, columns \\ "*")

  def select(%Query{} = query, columns) do
    returning = query.type in [:insert, :update, :delete, :upsert] or query.returning
    %{query | select: normalize_select(columns), returning: returning}
  end

  @doc "Select columns with optional `:head` and `:count` modifiers."
  def select(%Query{} = query, columns, opts) when is_list(opts) do
    query = select(query, columns)
    with_count(%{query | head: if(opts[:head], do: true, else: query.head)}, opts[:count])
  end

  defp normalize_select("*"), do: []
  defp normalize_select(columns) when is_list(columns), do: columns

  defp normalize_select(columns) when is_binary(columns) do
    for col <- String.split(columns, ","),
        col = String.trim(col),
        col != "",
        do: parse_select_col(col)
  end

  defp parse_select_col(col) do
    case String.split(col, ":", parts: 2) do
      [name, source] when name != "" and source != "" -> select_alias(name, source)
      [col] -> col
    end
  end

  defp select_alias(name, source) do
    if String.contains?(source, "("),
      do: String.replace(source, ~r/\(.*\)$/, ""),
      else: "#{source} AS #{name}"
  end

  for op <- [:eq, :neq, :gt, :lt, :gte, :lte, :is, :like, :nlike, :ilike, :nilike] do
    @doc "Filter a column using the `#{op}` operator."
    def unquote(op)(%Query{} = q, col, val), do: append_filter(q, {unquote(op), col, val})
  end

  @containment [contains: :cs, contained_in: :cd, contained_by: :cd, overlaps: :ov]
  @ranges [range_lt: :sl, range_gt: :sr, range_gte: :nxl, range_lte: :nxr, range_adjacent: :adj]
  for {name, op} <- @containment ++ @ranges do
    @doc "Apply the PostgREST `#{op}` containment or range operator."
    def unquote(name)(%Query{} = q, col, val), do: append_filter(q, {unquote(op), col, val})
  end

  @doc "Match NULL values."
  def is_null(%Query{} = query, column), do: is(query, column, nil)
  @doc "Match non-NULL values."
  def is_not_null(%Query{} = query, column), do: not_filter(query, column, :is, nil)

  @doc "Match any of the supplied values."
  def in_list(%Query{} = query, col, values) when is_list(values),
    do: append_filter(query, {:in, col, values})

  @doc "Alias for `in_list/3`."
  def filter_in(%Query{} = query, col, values) when is_list(values),
    do: in_list(query, col, values)

  @doc "Exclude the supplied values."
  def not_in_list(%Query{} = query, col, values) when is_list(values),
    do: not_filter(query, col, :in, values)

  for op <- [:like, :ilike] do
    @doc "Match all patterns using `#{op}`."
    def unquote(:"#{op}_all_of")(%Query{} = query, col, patterns) when is_list(patterns),
      do: %{query | filters: query.filters ++ Enum.map(patterns, &{unquote(op), col, &1})}

    @doc "Match any pattern using `#{op}`."
    def unquote(:"#{op}_any_of")(%Query{} = query, col, patterns) when is_list(patterns),
      do: %{query | or_filters: query.or_filters ++ [Enum.map(patterns, &{unquote(op), col, &1})]}
  end

  defp append_filter(query, filter), do: %{query | filters: query.filters ++ [filter]}
  defp append_not_filter(query, filter), do: %{query | not_filters: query.not_filters ++ [filter]}

  # -- Pagination / Ordering --

  for {key, doc} <- [limit: "Limit the number of rows.", offset: "Skip the given number of rows."] do
    @doc doc
    def unquote(key)(%Query{} = query, n, opts \\ []) when is_integer(n) and n >= 0,
      do: %{
        query
        | unquote(key) => n,
          unquote(:"#{key}_referenced_table") => referenced_table(opts)
      }
  end

  @doc "Append a sort column with optional direction, null placement, and referenced table."
  def order(query, column, direction_or_opts \\ :asc)

  def order(%Query{} = q, col, direction) when is_atom(direction),
    do: order(q, col, direction, [])

  def order(%Query{} = q, col, opts) when is_list(opts),
    do: order(q, col, if(opts[:ascending] == false, do: :desc, else: :asc), opts)

  def order(%Query{} = q, col, direction, opts) when is_list(opts) do
    order_opts =
      Enum.reject(opts, fn {key, _} -> key in [:referenced_table, :foreign_table, :ascending] end)

    entry = if order_opts == [], do: {direction, col}, else: {direction, col, order_opts}
    %{q | order_by: q.order_by ++ [with_reference(entry, opts)]}
  end

  defp referenced_table(opts), do: opts[:referenced_table] || opts[:foreign_table]

  defp with_reference(entry, opts) do
    if ref = referenced_table(opts), do: {entry, referenced_table: ref}, else: entry
  end

  @doc "Apply a PostgREST-style operator or alias, including `not.<operator>`."
  def filter(%Query{} = q, _col, :or, group), do: or_filter(q, group)

  def filter(%Query{} = q, col, :not, {op, value}) when is_atom(op),
    do: not_filter(q, col, op, value)

  def filter(%Query{} = q, col, :not, value), do: not_filter(q, col, :eq, value)

  def filter(%Query{} = q, col, op, value) when is_atom(op),
    do: append_filter(q, {normalize_operator(op), col, value})

  def filter(%Query{} = q, col, "not." <> op, value), do: not_filter(q, col, op, value)

  def filter(%Query{} = q, col, op, value) when is_binary(op),
    do: filter(q, col, String.to_existing_atom(op), value)

  @doc "Negate a filter using a PostgREST-style operator or alias."
  def not_filter(%Query{} = q, col, op, value) when is_atom(op),
    do: append_not_filter(q, {normalize_operator(op), col, value})

  def not_filter(%Query{} = q, col, op, value) when is_binary(op),
    do: not_filter(q, col, String.to_existing_atom(op), value)

  @doc "Append an OR group, optionally for a referenced table."
  def or_filter(query, filters, opts \\ [])
  def or_filter(%Query{} = q, [], _opts), do: q

  def or_filter(%Query{} = q, filters, opts) when is_list(filters) do
    group =
      Enum.map(filters, fn
        {op, col, val} -> {normalize_operator(op), col, val}
        {col, val} -> {:eq, col, val}
      end)

    %{q | or_filters: q.or_filters ++ [with_reference(group, opts)]}
  end

  @doc "Search text with a PostgreSQL configuration and plain, phrase, or websearch mode."
  def text_search(query, column, query_text, opts \\ [])

  def text_search(%Query{} = query, column, query_text, opts) when is_list(opts) do
    type = opts[:type] || :plain

    op =
      case type do
        :plain -> :plfts
        :phrase -> :phfts
        :websearch -> :wfts
        other when is_atom(other) -> other
      end

    append_filter(query, {op, {column, opts[:config] || "english"}, query_text})
  end

  # For backward compat: text_search(query, col, query_text, "english") — 4th arg as string config
  def text_search(%Query{} = q, col, text, cfg) when is_binary(cfg), do: fts(q, col, text, cfg)

  for op <- [:fts, :plfts, :phfts, :wfts] do
    @doc "Apply the `#{op}` full-text search operator."
    def unquote(op)(%Query{} = query, column, query_text, opts \\ []) do
      config = if is_list(opts), do: opts[:config] || "english", else: opts
      append_filter(query, {unquote(op), {column, config}, query_text})
    end
  end

  @doc "Supabase `.match(map)` equivalent — multiple eq filters ANDed together."
  def match(%Query{} = query, conditions) when is_map(conditions) do
    new_filters = Enum.map(conditions, fn {col, val} -> {:eq, col, val} end)
    %{query | filters: query.filters ++ new_filters}
  end

  @doc "Request an exact, planned, or estimated count."
  def count(%Query{} = query, mode \\ :exact)
      when mode in [:exact, :planned, :estimated] do
    %{query | count: mode}
  end

  for {flag, doc} <- [
        single: "Require exactly one row within the requested page.",
        maybe_single: "Require at most one row within the requested page, returning nil for none."
      ] do
    @doc doc
    def unquote(flag)(%Query{} = query),
      do: %{query | unquote(flag) => true, limit: query.limit || 2}
  end

  @doc "Select an inclusive range of rows."
  def range(%Query{} = query, from, to, opts \\ []) do
    limit = max(0, to - from + 1)
    from = max(0, from)
    ref_table = referenced_table(opts)

    %{
      query
      | limit: limit,
        offset: from,
        limit_referenced_table: ref_table || query.limit_referenced_table,
        offset_referenced_table: ref_table || query.offset_referenced_table
    }
  end

  @explain_flags [:analyze, :verbose, :settings, :buffers, :wal]
  @explain_defaults Enum.map(@explain_flags, &{&1, false}) ++ [format: :text]
  @doc "Return the PostgreSQL query plan as text or JSON."
  def explain(%Query{} = q, opts \\ []),
    do: %{q | explain_opts: Keyword.merge(@explain_defaults, opts)}

  for {flag, doc} <- [
        csv: "Return selected rows as CSV.",
        geojson: "Return selected rows as a GeoJSON feature collection.",
        throw_on_error: "Unwrap successful results and raise on errors.",
        rollback: "Execute the query in a transaction and roll it back."
      ] do
    @doc doc
    def unquote(flag)(%Query{} = query), do: %{query | unquote(flag) => true}
  end

  @doc "Set the schema on a query or return a schema-bound table builder."
  def schema(%Query{} = q, name) when is_binary(name), do: %{q | schema: name}
  def schema(%Conn{} = conn, name) when is_binary(name), do: &schema(from(conn, &1), name)
  @doc "Limit how many rows an UPDATE or DELETE can affect."
  def max_affected(%Query{} = q, n) when is_integer(n) and n >= 0, do: %{q | max_affected: n}

  @doc "Execute raw SQL and return rows as maps with string keys."
  def sql(%Conn{} = conn, sql, params) when is_binary(sql) and is_list(params) do
    case query(conn, sql, params) do
      {:ok, %{rows: rows, columns: cols}} when is_list(rows) -> {:ok, rows_to_maps(cols, rows)}
      {:ok, _} -> {:ok, []}
      {:error, _} = err -> err
    end
  end

  for {name, doc} <- [
        query: "Execute raw SQL and return the driver result.",
        query!: "Execute raw SQL and raise on error."
      ] do
    @doc doc
    def unquote(name)(%Conn{} = conn, sql, params) when is_binary(sql) and is_list(params),
      do:
        SQL.unquote(name)(
          resolve_repo(conn),
          normalize_placeholders(sql, conn.adapter),
          params
        )
  end

  for name <- [:sql, :query, :query!] do
    def unquote(name)(sql, params \\ []) when is_binary(sql),
      do: unquote(name)(default_conn(), sql, params)
  end

  @doc "Insert rows with optional `:count` and `:default_to_null` settings."
  def insert(%Query{} = q, data, opts \\ []) when is_map(data) or is_list(data) do
    default = Keyword.get(opts, :default_to_null, true)
    with_count(%{q | type: :insert, data: data, default_to_null: default}, opts[:count])
  end

  @doc "Update matching rows with an optional `:count`."
  def update(%Query{} = q, data, opts \\ []) when is_map(data),
    do: with_count(%{q | type: :update, data: data}, opts[:count])

  @doc "Delete matching rows with an optional `:count`."
  def delete(%Query{} = q, opts \\ []), do: with_count(%{q | type: :delete}, opts[:count])

  @doc "Upsert rows with conflict, duplicate, default, and count options."
  def upsert(%Query{} = q, data, opts \\ []) when is_map(data) or is_list(data) do
    default = Keyword.get(opts, :default_to_null, true)

    upsert = [
      on_conflict: opts[:on_conflict],
      ignore_duplicates: Keyword.get(opts, :ignore_duplicates, false),
      default_to_null: default
    ]

    with_count(
      %{q | type: :upsert, data: data, upsert_opts: upsert, default_to_null: default},
      opts[:count]
    )
  end

  defp with_count(query, mode), do: if(mode, do: count(query, mode), else: query)

  @doc "Call a PostgreSQL function with named arguments and optional `:head`, `:count`, and `:conn`."
  def rpc(function_name, params \\ %{}, opts \\ []) do
    conn = opts[:conn] || default_conn()

    if conn.adapter == :sqlite do
      raise "NexBase.rpc is not supported with SQLite (stored procedures are a PostgreSQL feature)"
    end

    {keys, values} = params |> Map.to_list() |> Enum.unzip()

    args =
      keys
      |> Enum.with_index(1)
      |> Enum.map_join(", ", fn {key, i} -> "#{quote_ident(key)} := $#{i}" end)

    sql = "SELECT * FROM #{quote_ident(function_name)}(#{args})"

    case SQL.query(resolve_repo(conn), sql, values) do
      {:ok, %{rows: rows, columns: cols}} ->
        data = unless opts[:head], do: rows_to_maps(cols, rows)
        if opts[:count], do: {:ok, data, length(rows)}, else: {:ok, data}

      {:error, _} = err ->
        err
    end
  end

  @doc "Run a zero-arity function in a transaction with optional `:conn` and `:timeout`."
  def transaction(fun, opts \\ []) when is_function(fun, 0) do
    repo = resolve_repo(Keyword.get(opts, :conn) || default_conn())
    repo.transaction(fun, timeout: Keyword.get(opts, :timeout, 60_000))
  end

  @doc "Execute a query and raise on error."
  def run!(%Query{} = query), do: run(%{query | throw_on_error: false}) |> unwrap_result()

  defp unwrap_result({:ok, result}), do: result
  defp unwrap_result({:ok, result, count}), do: {result, count}
  defp unwrap_result({:error, error}), do: raise("Query failed: #{inspect(error)}")

  @doc "Return exactly one row or raise."
  def one!(%Query{} = q), do: fetch_one(q, :exactly)
  @doc "Return one row or nil, raising when multiple rows match."
  def maybe_one(%Query{} = q), do: fetch_one(q, :at_most)

  defp fetch_one(q, mode) do
    q = if q.type in [:insert, :update, :delete, :upsert], do: %{q | type: :select}, else: q
    expectation = if mode == :exactly, do: "exactly", else: "at most"

    q = %{
      q
      | limit: min(q.limit || 2, 2),
        count: nil,
        single: false,
        maybe_single: false,
        throw_on_error: false
    }

    case run(q) do
      {:ok, [row]} -> row
      {:ok, []} when mode == :at_most -> nil
      {:ok, []} -> raise "Expected exactly one row, got none"
      {:ok, [_, _ | _]} -> raise "Expected #{expectation} one row, got more"
      {:error, _} = err -> unwrap_result(err)
    end
  end

  @doc "Execute a select eagerly and return its rows."
  def stream(%Query{} = q, _opts \\ []) do
    resolve_repo(q.conn || default_conn())

    case run(%{q | type: :select, throw_on_error: false}) do
      {:ok, rows, _} -> rows
      result -> unwrap_result(result)
    end
  end

  @doc "Execute a query, returning data, an optional count, or an error."
  def run(%Query{throw_on_error: true} = query), do: run!(%{query | throw_on_error: false})

  def run(%Query{rollback: true} = query) do
    repo = resolve_repo(query.conn || default_conn())
    tag = make_ref()
    result = repo.transaction(fn -> repo.rollback({tag, run(%{query | rollback: false})}) end)

    case result do
      {:error, {^tag, inner}} -> inner || {:ok, []}
      {:error, reason} -> {:error, reason}
    end
  end

  def run(%Query{type: type} = query)
      when type in [:select, :insert, :upsert, :update, :delete] do
    conn = query.conn || default_conn()
    repo = resolve_repo(conn)

    case type do
      :select -> run_select(query, repo, conn.adapter)
      _ -> mutation_result(run_mutation(query, repo, conn.adapter), query)
    end
  rescue
    e -> {:error, e}
  end

  defp run_mutation(%Query{type: :insert} = q, repo, adapter) do
    rows = prepare_rows(q.data, q.default_to_null)

    if q.returning and adapter == :sqlite do
      sqlite_insert(repo, q, rows, nil)
    else
      repo.insert_all(q.table, rows, returning_opts(q))
    end
  end

  defp run_mutation(%Query{type: :upsert} = q, repo, adapter) do
    opts = q.upsert_opts
    target = opts[:on_conflict]
    action = if opts[:ignore_duplicates], do: :nothing, else: :replace_all
    rows = prepare_rows(q.data, Keyword.get(opts, :default_to_null, true))

    if adapter == :sqlite do
      # The SQLite Ecto adapter cannot replace all fields in a schemaless upsert.
      sqlite_insert(repo, q, rows, {action, target})
    else
      opts = [on_conflict: action] ++ if(target, do: [conflict_target: target], else: [])
      repo.insert_all(q.table, rows, opts ++ returning_opts(q))
    end
  end

  defp run_mutation(%Query{} = q, repo, adapter) do
    # Raw writes must enforce the same unsupported-filter errors as Ecto writes.
    ecto = apply_mutation_filters(q, adapter)

    cond do
      adapter == :sqlite and (q.returning or q.max_affected != nil) -> sqlite_mutation(repo, q)
      q.max_affected != nil and adapter == :postgres -> postgres_limited_mutation(repo, q)
      q.type == :update -> update_all(repo, ecto, q)
      q.type == :delete -> repo.delete_all(ecto, returning_opts(q))
    end
  end

  defp update_all(repo, ecto, q),
    do: repo.update_all(ecto, [set: Enum.to_list(q.data)] ++ returning_opts(q))

  defp prepare_rows(data, defaults?) do
    rows = if is_list(data), do: data, else: [data]
    if defaults?, do: rows, else: Enum.map(rows, &omit_nil_values/1)
  end

  defp omit_nil_values(row), do: Map.new(Enum.reject(row, fn {_k, v} -> is_nil(v) end))
  defp returning_opts(%Query{returning: false}), do: []
  defp returning_opts(%Query{select: []}), do: [returning: true]

  defp returning_opts(%Query{select: fields}),
    do: [returning: Enum.map(fields, &returning_field/1)]

  defp returning_field(col), do: col |> split_alias() |> hd() |> String.to_atom()

  defp sqlite_insert(_repo, _q, [], _conflict), do: {0, nil}

  defp sqlite_insert(repo, q, rows, conflict) do
    keys = rows |> Enum.flat_map(&Map.keys/1) |> Enum.uniq()
    columns = Enum.map(keys, &to_string/1)
    row_sql = "(" <> Enum.map_join(columns, ", ", fn _ -> "?" end) <> ")"
    values_sql = Enum.map_join(rows, ", ", fn _ -> row_sql end)
    params = Enum.flat_map(rows, fn row -> Enum.map(keys, &Map.get(row, &1)) end)

    sql =
      "INSERT INTO #{quote_ident(q.table)} (#{join_idents(columns)}) VALUES #{values_sql}"

    sqlite_returning(repo, q, sql <> conflict_sql(columns, conflict), params)
  end

  defp conflict_sql(_columns, nil), do: ""

  defp conflict_sql(columns, {action, target}) do
    targets =
      cond do
        is_nil(target) -> columns
        is_atom(target) or is_binary(target) -> [to_string(target)]
        is_list(target) -> Enum.map(target, &to_string/1)
        true -> columns
      end

    updates = for col <- columns, col not in targets, do: quote_ident(col)
    prefix = " ON CONFLICT (#{join_idents(targets)}) DO "

    if action == :nothing or updates == [] do
      prefix <> "NOTHING"
    else
      prefix <> "UPDATE SET " <> Enum.map_join(updates, ", ", &"#{&1} = excluded.#{&1}")
    end
  end

  defp sqlite_mutation(repo, q) do
    {base, values} = mutation_sql(q, :sqlite)
    {where, params} = build_where(q, :sqlite)

    sql =
      if q.max_affected do
        # SQLite's optional UPDATE/DELETE LIMIT extension is not always compiled in.
        table = quote_ident(q.table)
        id = sqlite_rowid(repo, table)
        "#{base} WHERE #{id} IN (SELECT #{id} FROM #{table}#{where} LIMIT #{q.max_affected})"
      else
        base <> where
      end

    if q.returning do
      sqlite_returning(repo, q, sql, values ++ params)
    else
      returned_mutation(SQL.query!(repo, sql, values ++ params), false, [])
    end
  end

  defp sqlite_rowid(repo, table) do
    # A declared column can shadow a rowid alias and match more rows than the cap.
    %{rows: rows} = SQL.query!(repo, "PRAGMA table_xinfo(#{table})", [])
    columns = Enum.map(rows, &String.downcase(Enum.at(&1, 1)))

    Enum.find(~w(rowid _rowid_ oid), &(&1 not in columns)) ||
      raise ArgumentError, "No unshadowed SQLite rowid available for max_affected"
  end

  defp sqlite_returning(repo, q, sql, params) do
    cols = select_columns(q.select, &quote_returning_field/1)
    names = sqlite_column_names(repo, q)
    result = SQL.query!(repo, sql <> " RETURNING " <> cols, params)
    returned_mutation(result, true, names)
  end

  # Exqlite can return mutation rows without column metadata.
  defp sqlite_column_names(repo, %{table: table, select: []}) do
    case SQL.query(repo, "PRAGMA table_info(#{quote_ident(table)})", []) do
      {:ok, %{rows: rows}} -> Enum.map(rows, &Enum.at(&1, 1))
      _ -> []
    end
  end

  defp sqlite_column_names(_repo, q), do: Enum.map(q.select, &projection_name/1)
  defp projection_name(col), do: col |> split_alias() |> List.last()

  defp postgres_limited_mutation(repo, q) do
    {base, values} = mutation_sql(q, :postgres)
    {where, params} = build_where(q, :postgres, length(values) + 1)
    table = quote_ident(q.table)
    # A ctid is unique only within its physical table, including each partition.
    sql =
      "#{base} WHERE (tableoid, ctid) IN " <>
        "(SELECT tableoid, ctid FROM #{table}#{where} LIMIT #{q.max_affected})"

    returning = if q.returning, do: " RETURNING " <> select_columns(q.select), else: ""
    result = SQL.query!(repo, sql <> returning, values ++ params)
    returned_mutation(result, q.returning, [])
  end

  defp mutation_sql(%Query{type: :delete, table: table}, _adapter),
    do: {"DELETE FROM #{quote_ident(table)}", []}

  defp mutation_sql(%Query{type: :update, table: table, data: data}, adapter) do
    {cols, values} = Enum.unzip(data)

    set =
      cols
      |> Enum.with_index(1)
      |> Enum.map_join(", ", fn {col, i} ->
        "#{quote_ident(col)} = #{placeholder(i, adapter)}"
      end)

    {"UPDATE #{quote_ident(table)} SET #{set}", values}
  end

  defp returned_mutation(%{num_rows: count}, false, _names), do: {count, nil}

  defp returned_mutation(%{columns: cols, rows: rows}, true, names) do
    cols = Enum.map(if(cols == [], do: names, else: cols), &String.to_atom/1)
    {length(rows), rows_to_maps(cols, rows)}
  end

  defp mutation_result({count, rows}, q) do
    data = mutation_data(count, rows)
    result = if is_nil(q.count), do: {:ok, data}, else: {:ok, data, count}
    handle_single(result, q)
  end

  defp mutation_data(count, rows) when rows in [[], nil], do: %{count: count}
  defp mutation_data(count, rows), do: %{count: count, data: Enum.map(rows, &normalize_row/1)}

  defp normalize_row(%_{} = row), do: Map.from_struct(row)
  defp normalize_row(row) when is_map(row), do: row

  defp resolve_repo(%Conn{repo_module: repo, name: name}) do
    if name != repo, do: repo.put_dynamic_repo(name)
    repo
  end

  defp run_select(q, repo, adapter) do
    columns =
      cond do
        q.head -> "NULL"
        q.explain_opts -> "1"
        q.select in [nil, ["*"]] -> "*"
        true -> select_columns(q.select)
      end

    table = if q.schema, do: join_idents([q.schema, q.table], "."), else: quote_ident(q.table)
    {where, params} = build_where(q, adapter)
    tail = where <> build_order(q.order_by) <> select_page(q, adapter)
    sql = "#{explain_prefix(q.explain_opts)}SELECT #{columns} FROM #{table}#{tail}"

    with {:ok, %{rows: rows, columns: cols}} <- SQL.query(repo, sql, params) do
      select_result(q, rows, cols, {table, where, params}, repo, adapter)
    end
  end

  defp select_page(%{head: true}, _adapter), do: ""

  defp select_page(%{limit: nil, offset: offset}, :sqlite) when is_integer(offset),
    do: " LIMIT -1 OFFSET #{offset}"

  defp select_page(q, _adapter),
    do: pagination_clause("LIMIT", q.limit) <> pagination_clause("OFFSET", q.offset)

  defp pagination_clause(name, value), do: if(value, do: " #{name} #{value}", else: "")

  defp explain_prefix(nil), do: ""

  defp explain_prefix(opts) do
    flags = for flag <- @explain_flags, opts[flag], do: String.upcase(Atom.to_string(flag))
    flags = if opts[:format] == :json, do: flags ++ ["FORMAT JSON"], else: flags
    "EXPLAIN (#{Enum.join(flags, ", ")}) "
  end

  defp select_columns(fields, quote_field \\ &quote_select_field/1),
    do: if(fields == [], do: "*", else: Enum.map_join(fields, ", ", quote_field))

  defp rows_to_maps(cols, rows), do: Enum.map(rows, &Map.new(Enum.zip(cols, &1)))

  defp select_result(q, rows, cols, source, repo, adapter) do
    cond do
      q.csv ->
        {:ok, rows_to_csv(cols, rows)}

      q.geojson ->
        {:ok, rows_to_geojson(cols, rows)}

      q.explain_opts && q.explain_opts[:format] == :json ->
        {:ok, hd(hd(rows))}

      q.explain_opts ->
        {:ok, Enum.map_join(rows, "\n", fn [line] -> line end)}

      q.head ->
        attach_count([], q, source, repo, adapter)

      true ->
        rows_to_maps(cols, rows) |> attach_count(q, source, repo, adapter) |> handle_single(q)
    end
  end

  defp rows_to_csv(cols, rows) do
    header = csv_line(cols)
    body = Enum.map_join(rows, "\n", &csv_line/1)
    if body == "", do: header, else: header <> "\n" <> body
  end

  defp csv_line(row), do: Enum.map_join(row, ",", &csv_escape/1)
  defp csv_escape(nil), do: ""

  defp csv_escape(val) when is_binary(val) do
    if String.contains?(val, [",", "\"", "\n", "\r"]),
      do: ~s("#{String.replace(val, "\"", "\"\"")}"),
      else: val
  end

  defp csv_escape(val), do: to_string(val)

  defp rows_to_geojson(cols, rows) do
    keys = Enum.map(cols, &String.to_atom/1)
    idx = Enum.find_index(keys, &(&1 in [:geometry, :geom, :geom_geojson]))
    geom_key = if idx, do: Enum.at(keys, idx)

    features =
      for row <- rows do
        geometry = if idx, do: Enum.at(row, idx)
        geometry = if is_binary(geometry), do: Jason.decode!(geometry), else: geometry
        props = Map.new(Enum.reject(Enum.zip(keys, row), fn {key, _} -> key == geom_key end))
        %{"type" => "Feature", "geometry" => geometry, "properties" => props}
      end

    %{"type" => "FeatureCollection", "features" => features}
  end

  defp handle_single(result, %{single: single, maybe_single: maybe}) when single or maybe do
    rows =
      case elem(result, 1) do
        %{count: _, data: rows} -> rows
        data -> data
      end

    case rows do
      [row] -> put_elem(result, 1, row)
      [] when not single -> put_elem(result, 1, nil)
      [] -> cardinality_error("JSON object requested, no rows returned")
      [_, _ | _] -> cardinality_error("JSON object requested, multiple rows returned")
      _ -> result
    end
  end

  defp handle_single(result, _q), do: result

  defp cardinality_error(message), do: {:error, %RuntimeError{message: message}}

  defp attach_count(data, %{count: nil}, _source, _repo, _adapter), do: {:ok, data}

  defp attach_count(data, q, source, repo, adapter) do
    {sql, params} = count_sql(q.count, source, q.table, adapter)
    total = read_count(SQL.query(repo, sql, params), q.count, length(data))
    {:ok, data, total}
  end

  # SQLite has no PostgreSQL planner estimates. Count all matches before pagination.
  defp count_sql(_, {table, where, params}, _, :sqlite),
    do: {"SELECT COUNT(*) FROM #{table}#{where}", params}

  defp count_sql(:planned, _, table, adapter),
    do:
      {"SELECT reltuples::bigint FROM pg_class WHERE relname = " <> placeholder(1, adapter),
       [table]}

  defp count_sql(mode, {table, where, params}, _, _) when mode in [:exact, :estimated] do
    prefix = if mode == :exact, do: "SELECT COUNT(*)", else: "EXPLAIN SELECT *"
    {"#{prefix} FROM #{table}#{where}", params}
  end

  defp read_count({:ok, %{rows: [[n]]}}, _mode, _) when is_number(n), do: trunc(n)

  defp read_count({:ok, %{rows: [[n]]}}, _mode, fallback) when is_binary(n) do
    case Integer.parse(n) do
      {count, _} -> count
      :error -> fallback
    end
  end

  defp read_count({:ok, %{rows: rows}}, :estimated, _) when is_list(rows) do
    Enum.find_value(rows, 0, fn [line] ->
      case Regex.run(~r/rows=(\d+)/, to_string(line)) do
        [_, n] -> String.to_integer(n)
        _ -> nil
      end
    end)
  end

  defp read_count(_result, _mode, fallback), do: fallback

  # The same WHERE compiler serves reads, counts, and raw writes.
  defp build_where(query, adapter, first_param \\ 1)
  defp build_where(%{filters: [], not_filters: [], or_filters: []}, _, _), do: {"", []}

  defp build_where(q, adapter, first_param) do
    {plain, state} = compile_filters(q.filters, {[], first_param}, adapter)
    {negated, state} = compile_filters(q.not_filters, state, adapter)

    {groups, {params, _}} =
      Enum.map_reduce(q.or_filters, state, fn group, state ->
        {clauses, state} = compile_filters(unwrap_group(group), state, adapter)
        {"(" <> Enum.join(clauses, " OR ") <> ")", state}
      end)

    clauses = plain ++ Enum.map(negated, &"NOT (#{&1})") ++ groups
    {" WHERE " <> Enum.join(clauses, " AND "), Enum.reverse(params)}
  end

  defp compile_filters(filters, state, adapter) do
    Enum.map_reduce(filters, state, fn filter, {params, idx} ->
      {sql, values, next_idx} = filter_to_sql(filter, idx, adapter)
      {sql, {Enum.reverse(values, params), next_idx}}
    end)
  end

  # Referenced-table options are retained on the query, but SQL targets its main table.
  defp unwrap_group({group, referenced_table: _}), do: group
  defp unwrap_group(group), do: group

  @comparisons [
    eq: {:==, :neq, "="},
    neq: {:!=, :eq, "!="},
    gt: {:>, :lte, ">"},
    lt: {:<, :gte, "<"},
    gte: {:>=, :lt, ">="},
    lte: {:<=, :gt, "<="}
  ]
  @patterns [like: "LIKE", nlike: "NOT LIKE", ilike: "ILIKE", nilike: "NOT ILIKE"]
  @array_ops [cs: "@>", cd: "<@", ov: "&&"]
  @range_ops [sl: "<<", sr: ">>", nxr: "&>", nxl: "&<", adj: "-|-"]
  @search_ops [
    fts: "plainto_tsquery",
    plfts: "plainto_tsquery",
    phfts: "phraseto_tsquery",
    wfts: "websearch_to_tsquery"
  ]
  @search_names Keyword.keys(@search_ops)
  @sql_ops Map.new(
             Enum.map(@comparisons, fn {op, {_, _, sql}} -> {op, sql} end) ++
               @patterns ++ @array_ops ++ @range_ops
           )
  @sqlite_ops %{ilike: "LIKE", nilike: "NOT LIKE", cd: "=", ov: "="}

  defp filter_to_sql({:is, col, val}, idx, adapter) do
    case Map.fetch(
           %{
             nil => "NULL",
             :null => "NULL",
             true => "TRUE",
             false => "FALSE",
             :unknown => "UNKNOWN"
           },
           val
         ) do
      {:ok, literal} -> {"#{quote_ident(col)} IS #{literal}", [], idx}
      :error -> filter_to_sql({:eq, col, val}, idx, adapter)
    end
  end

  defp filter_to_sql({:in, _col, []}, idx, _adapter), do: {"1 = 0", [], idx}

  defp filter_to_sql({:in, col, values}, idx, adapter) do
    slots = Enum.map_join(0..(length(values) - 1), ", ", &placeholder(idx + &1, adapter))
    {"#{quote_ident(col)} IN (#{slots})", values, idx + length(values)}
  end

  defp filter_to_sql({op, {col, _config}, text}, idx, :sqlite) when op in @search_names,
    do: filter_to_sql({:like, col, "%#{text}%"}, idx, :sqlite)

  defp filter_to_sql({op, {col, config}, text}, idx, _) when op in @search_names do
    # Bind both configuration and search text. Only the static function name becomes SQL.
    func = Keyword.fetch!(@search_ops, op)
    config_slot = "$#{idx}::regconfig"

    sql =
      "to_tsvector(#{config_slot}, #{quote_ident(col)}) @@ #{func}(#{config_slot}, $#{idx + 1})"

    {sql, [config, text], idx + 2}
  end

  defp filter_to_sql({:cs, col, values}, idx, :sqlite) do
    filters = Enum.map(values, &{:like, col, "%#{inspect(&1)}%"})
    {clauses, {params, next_idx}} = compile_filters(filters, {[], idx}, :sqlite)
    {"(" <> Enum.join(clauses, " AND ") <> ")", Enum.reverse(params), next_idx}
  end

  defp filter_to_sql({op, col, val}, idx, adapter) do
    sql_op =
      if adapter == :sqlite,
        do: Map.get(@sqlite_ops, op) || sql_operator(op),
        else: sql_operator(op)

    {"#{quote_ident(col)} #{sql_op} #{placeholder(idx, adapter)}", [val], idx + 1}
  end

  defp sql_operator(op), do: Map.get_lazy(@sql_ops, op, fn -> Atom.to_string(op) end)
  defp placeholder(_idx, :sqlite), do: "?"
  defp placeholder(idx, _), do: "$#{idx}"

  defp build_order([]), do: ""
  defp build_order(order), do: " ORDER BY " <> Enum.map_join(order, ", ", &order_field/1)
  defp order_field({clause, referenced_table: _}), do: order_field(clause)
  defp order_field({dir, col}), do: "#{quote_ident(col)} #{direction_sql(dir)}"
  defp order_field({dir, col, opts}), do: order_field({dir, col}) <> nulls_sql(opts)

  defp direction_sql(dir) do
    dir = dir |> Atom.to_string() |> String.downcase()
    if dir in ["desc", "descending", "dsc"], do: "DESC", else: "ASC"
  end

  defp nulls_sql(opts) do
    case Keyword.fetch(opts, :nulls_first) do
      {:ok, first} -> if first, do: " NULLS FIRST", else: " NULLS LAST"
      :error -> if opts[:nulls_last], do: " NULLS LAST", else: ""
    end
  end

  defp normalize_placeholders(sql, :sqlite), do: Regex.replace(~r/\$\d+/, sql, "?")
  defp normalize_placeholders(sql, _), do: sql

  defp quote_ident(ident) when is_atom(ident), do: quote_ident(Atom.to_string(ident))
  defp quote_ident(ident) when is_binary(ident), do: ~s("#{String.replace(ident, "\"", "\"\"")}")

  defp split_alias(col) when is_atom(col), do: [Atom.to_string(col)]
  defp split_alias(col), do: col |> String.split(" AS ", parts: 2) |> Enum.map(&String.trim/1)
  defp join_idents(cols, sep \\ ", "), do: Enum.map_join(cols, sep, &quote_ident/1)
  defp quote_returning_field(col), do: col |> split_alias() |> join_idents(" AS ")

  # Preserve raw expressions in string projections (e.g. count(*)).
  defp quote_select_field(col) when is_atom(col), do: quote_ident(col)

  defp quote_select_field(col) when is_binary(col) do
    if String.contains?(col, " AS ") or Regex.match?(~r/^[A-Za-z_][A-Za-z0-9_\.]*$/, col),
      do: quote_returning_field(col),
      else: col
  end

  @aliases %{
    equals: :eq,
    not_equals: :neq,
    greater_than: :gt,
    greater_than_or_equal: :gte,
    less_than: :lt,
    less_than_or_equal: :lte,
    in_list: :in,
    is_null: :is,
    not_like: :nlike,
    not_ilike: :nilike,
    contains: :cs,
    contained_in: :cd,
    containedBy: :cd,
    overlaps: :ov,
    strictly_left: :sl,
    strictly_right: :sr,
    not_extend_right: :nxr,
    not_extend_left: :nxl,
    adjacent: :adj,
    text_search: :fts,
    full_text_search: :fts,
    phrase_full_text_search: :phfts,
    plain_full_text_search: :plfts,
    web_search: :wfts
  }
  defp normalize_operator(op), do: Map.get(@aliases, op, op)

  # Ecto writes distinguish standalone, negated, and grouped filters.
  defp apply_mutation_filters(q, adapter) do
    source = q.table

    base =
      Enum.reduce(
        q.filters,
        Ecto.Query.from(t in source),
        &apply_dynamic(&2, write_filter(&1, adapter))
      )

    base = Enum.reduce(q.not_filters, base, &apply_dynamic(&2, negated_filter(&1, adapter)))
    Enum.reduce(q.or_filters, base, &apply_or_group(&2, unwrap_group(&1), adapter))
  end

  defp apply_dynamic(query, dynamic), do: where(query, ^dynamic)
  defp apply_or_group(query, [], _adapter), do: query

  defp apply_or_group(query, [first | rest], adapter) do
    dynamic =
      Enum.reduce(rest, basic_filter(first, adapter), fn filter, acc ->
        next = basic_filter(filter, adapter)
        dynamic(^acc or ^next)
      end)

    apply_dynamic(query, dynamic)
  end

  for {name, {operator, _inverse, _sql}} <- @comparisons do
    defp basic_filter({unquote(name), col, val}, _),
      do: dynamic([t], unquote(operator)(field(t, ^col), ^val))
  end

  defp basic_filter({:ilike, col, value}, :sqlite), do: basic_filter({:like, col, value}, :sqlite)
  defp basic_filter({:nilike, co, v}, :sqlite), do: basic_filter({:nlike, co, v}, :sqlite)

  for {name, inverse, function} <- [{:like, :nlike, :like}, {:ilike, :nilike, :ilike}] do
    defp basic_filter({unquote(name), col, pattern}, _),
      do: dynamic([t], unquote(function)(field(t, ^col), ^pattern))

    defp basic_filter({unquote(inverse), col, pattern}, _),
      do: dynamic([t], not unquote(function)(field(t, ^col), ^pattern))
  end

  defp basic_filter({:is, col, nil}, _), do: dynamic([t], is_nil(field(t, ^col)))
  defp basic_filter({:is, col, val}, _), do: dynamic([t], field(t, ^col) == ^val)
  defp basic_filter({:in, col, vals}, _), do: dynamic([t], field(t, ^col) in ^vals)

  defp basic_filter(filter, _) do
    raise "Unsupported filter operator for Ecto-based update/delete OR groups: #{inspect(filter)}"
  end

  defp negated_filter({:is, col, nil}, _), do: dynamic([t], not is_nil(field(t, ^col)))
  defp negated_filter({:is, col, val}, _), do: dynamic([t], field(t, ^col) != ^val)

  defp negated_filter({:in, col, vals}, _), do: dynamic([t], field(t, ^col) not in ^vals)

  @inverse Map.new(
             Enum.map(@comparisons, fn {op, {_, inverse, _}} -> {op, inverse} end) ++
               [like: :nlike, nlike: :like, ilike: :nilike, nilike: :ilike]
           )
  defp negated_filter({op, col, val}, adapter) when is_map_key(@inverse, op),
    do: basic_filter({Map.fetch!(@inverse, op), col, val}, adapter)

  defp negated_filter(filter, _),
    do: raise("Unsupported NOT filter operator for Ecto-based update/delete: #{inspect(filter)}")

  @basic_filter_ops Keyword.keys(@comparisons) ++ Keyword.keys(@patterns) ++ [:is, :in]
  defp write_filter({:is, col, :null}, adapter), do: basic_filter({:is, col, nil}, adapter)

  defp write_filter({op, _, _} = filter, adapter) when op in @basic_filter_ops,
    do: basic_filter(filter, adapter)

  for {op, sql} <- @array_ops do
    expr = "? #{sql} ?"

    defp write_filter({unquote(op), col, vals}, _),
      do: dynamic([t], fragment(unquote(expr), field(t, ^col), type(^vals, {:array, :any})))
  end

  for {op, sql} <- @range_ops do
    defp write_filter({unquote(op), col, val}, _),
      do: dynamic([t], fragment(unquote("? #{sql} ?"), field(t, ^col), ^val))
  end

  for {op, func} <- @search_ops do
    expr = "to_tsvector(?, ?) @@ #{func}(?, ?)"

    defp write_filter({unquote(op), {col, cfg}, text}, _),
      do: dynamic([t], fragment(unquote(expr), ^cfg, field(t, ^col), ^cfg, ^text))
  end

  defp write_filter(filter, _) do
    raise "Unsupported filter operator for Ecto-based update/delete: #{inspect(filter)}. " <>
            "Supported operators are: eq, neq, gt, lt, gte, lte, like, nlike, ilike, nilike, is, in, " <>
            "and array/range operators (cs, cd, ov, sl, sr, nxr, nxl, adj), plus fts/plfts/phfts/wfts."
  end
end
