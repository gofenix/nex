defmodule NexBase do
  @moduledoc "A Supabase-inspired query builder for PostgreSQL and SQLite."

  alias NexBase.{Conn, Query}

  @doc "Configure a repo with `:url`, `:ssl`, `:pool_size`, or `:start` to start it immediately."
  def init(opts \\ []) do
    url = opts[:url] || System.get_env("DATABASE_URL")
    {adapter, repo} = adapter_repo(url)
    first? = is_nil(Application.get_env(:nex_base, :default_conn))

    name = if first?, do: repo, else: connection_name()
    config = repo_config(adapter, url, opts[:pool_size] || 10, opts)
    conn = %Conn{name: name, adapter: adapter, repo_module: repo, repo_config: config}

    # Ecto merges the repo module's configuration into every named instance.
    # Keep the default separate so e.g. its SSL options cannot leak to another DB.
    if first? do
      Application.put_env(:nex_base, :repo_config, config)
      Application.put_env(:nex_base, :adapter, adapter)
      Application.put_env(:nex_base, :default_conn, conn)
    else
      Application.put_env(:nex_base, name, config)
    end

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

  @transaction_conn {__MODULE__, :transaction_conn}
  defp current_conn, do: Process.get(@transaction_conn) || default_conn()

  @doc "Returns the adapter for a connection (`:postgres` or `:sqlite`)."
  def adapter(%Conn{adapter: adapter}), do: adapter
  def adapter, do: current_conn().adapter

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
      [_, ":" <> _] -> col
      [name, source] -> select_alias(String.trim(name), String.trim(source))
      [col] -> col
    end
  end

  defp select_alias(name, source) when name == "" or source == "",
    do: raise(ArgumentError, "A projection alias needs both a name and a source")

  defp select_alias(name, source) do
    if String.contains?(source, "(") and not count_all?(source),
      do: String.replace(source, ~r/\(.*\)$/, ""),
      else: "#{source} AS #{name}"
  end

  defp count_all?(source), do: source in ["count(*)", "COUNT(*)"]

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
  def filter(%Query{} = q, _col, op, group) when op in [:or, "or"], do: or_filter(q, group)

  def filter(%Query{} = q, col, neg, {op, value})
      when neg in [:not, "not"] and (is_atom(op) or is_binary(op)),
      do: not_filter(q, col, op, value)

  def filter(%Query{} = q, col, neg, value) when neg in [:not, "not"],
    do: not_filter(q, col, :eq, value)

  def filter(%Query{} = q, col, "not." <> op, value), do: not_filter(q, col, op, value)

  def filter(%Query{} = q, col, op, value) when is_atom(op) or is_binary(op),
    do: append_filter(q, {normalize_operator(op), col, value})

  @doc "Negate a filter using a PostgREST-style operator or alias."
  def not_filter(%Query{} = q, col, op, value) when is_atom(op) or is_binary(op),
    do: append_not_filter(q, {normalize_operator(op), col, value})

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
    new_filters = Enum.map(Map.to_list(conditions), fn {col, val} -> {:eq, col, val} end)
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
    with_repo(conn, fn repo ->
      statement = normalize_placeholders(sql, conn.adapter)

      fetch = fn ->
        %{rows: rows, columns: cols} = repo.query!(statement, params)
        rows_to_maps(cols, rows || [])
      end

      # Exqlite can return values without column names for DML. Validate the
      # result before committing, without ever executing the statement twice.
      if conn.adapter == :sqlite and String.contains?(String.upcase(sql, :ascii), "RETURNING") do
        repo.transaction(fetch)
      else
        {:ok, fetch.()}
      end
    end)
  rescue
    error -> {:error, error}
  end

  for {name, doc} <- [
        query: "Execute raw SQL and return the driver result.",
        query!: "Execute raw SQL and raise on error."
      ] do
    @doc doc
    def unquote(name)(%Conn{} = conn, sql, params) when is_binary(sql) and is_list(params) do
      with_repo(conn, fn repo ->
        repo.unquote(name)(normalize_placeholders(sql, conn.adapter), params)
      end)
    end
  end

  for name <- [:sql, :query, :query!] do
    def unquote(name)(sql, params \\ []) when is_binary(sql),
      do: unquote(name)(current_conn(), sql, params)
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
    conn = opts[:conn] || current_conn()

    if conn.adapter == :sqlite do
      raise "NexBase.rpc is not supported with SQLite (stored procedures are a PostgreSQL feature)"
    end

    {keys, values} = params |> Map.to_list() |> Enum.unzip()

    args =
      keys
      |> Enum.with_index(1)
      |> Enum.map_join(", ", fn {key, i} -> "#{quote_ident(key)} := $#{i}" end)

    sql = "SELECT * FROM #{quote_ident(function_name)}(#{args})"

    case query(conn, sql, values) do
      {:ok, %{rows: rows, columns: cols}} ->
        data = unless opts[:head], do: rows_to_maps(cols, rows)
        if opts[:count], do: {:ok, data, length(rows)}, else: {:ok, data}

      {:error, _} = err ->
        err
    end
  end

  @doc """
  Run a zero-arity function on `:conn` with an optional `:timeout` in milliseconds.

  Returning `{:error, reason}` rolls back and returns that error. Any other value
  commits as `{:ok, value}`. Exceptions roll back and propagate. Calls in this
  process without an explicit connection use the transaction's connection.
  """
  def transaction(fun, opts \\ []) when is_function(fun, 0) do
    conn = opts[:conn] || current_conn()

    with_repo(conn, fn repo ->
      previous = Process.put(@transaction_conn, conn)

      try do
        repo.transaction(
          fn -> transaction_result(fun.(), &repo.rollback/1) end,
          timeout: Keyword.get(opts, :timeout, 60_000)
        )
      after
        if previous,
          do: Process.put(@transaction_conn, previous),
          else: Process.delete(@transaction_conn)
      end
    end)
  end

  defp transaction_result({:error, reason}, rollback), do: rollback.(reason)
  defp transaction_result(value, _rollback), do: value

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
        head: false,
        csv: false,
        geojson: false,
        explain_opts: nil,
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
    case run(%{q | type: :select, throw_on_error: false}) do
      {:ok, rows, _} -> rows
      result -> unwrap_result(result)
    end
  end

  @doc "Execute a query, returning data, an optional count, or an error."
  def run(%Query{throw_on_error: true} = query), do: run!(%{query | throw_on_error: false})

  def run(%Query{rollback: true} = query) do
    tag = make_ref()

    result =
      with_repo(query.conn || current_conn(), fn repo ->
        repo.transaction(fn -> repo.rollback({tag, run(%{query | rollback: false})}) end)
      end)

    case result do
      {:error, {^tag, inner}} -> inner || {:ok, []}
      {:error, reason} -> {:error, reason}
    end
  end

  def run(%Query{type: type} = query)
      when type in [:select, :insert, :upsert, :update, :delete] do
    conn = query.conn || current_conn()

    with_repo(conn, fn repo ->
      case type do
        :select -> run_select(query, repo, conn.adapter)
        _ -> run_mutation(query, repo, conn.adapter)
      end
    end)
  rescue
    e -> {:error, e}
  end

  defp table_sql(%{schema: nil, table: table}), do: quote_ident(table)
  defp table_sql(%{schema: schema, table: table}), do: join_idents([schema, table], ".")

  defp run_mutation(q, repo, adapter) do
    # SQLite upserts historically return the stored rows even without a trailing select.
    q = if adapter == :sqlite and q.type == :upsert, do: %{q | returning: true}, else: q
    run = fn -> mutation_result(execute_mutation(q, repo, adapter), q) end

    # Roll back ambiguous results and SQLite metadata errors after RETURNING.
    # Inserts with different default columns can span multiple statements.
    if (q.returning and (adapter == :sqlite or q.single or q.maybe_single)) or
         (is_list(q.data) and length(q.data) > 1) do
      case repo.transaction(fn ->
             case run.() do
               {:error, reason} -> repo.rollback(reason)
               result -> result
             end
           end) do
        {:ok, result} -> result
        {:error, reason} -> {:error, reason}
      end
    else
      run.()
    end
  end

  defp execute_mutation(%{type: type, data: []}, _, _) when type in [:insert, :upsert],
    do: {0, nil}

  defp execute_mutation(%{type: type} = q, repo, adapter) when type in [:insert, :upsert] do
    rows = Enum.map(List.wrap(q.data), &write_row(&1, q.default_to_null, adapter))
    conflict = conflict_target(repo, q, adapter)

    # Keep input order when rows omit different keys. SQLite has no per-cell DEFAULT.
    batches =
      if q.default_to_null do
        columns = rows |> Enum.flat_map(&Map.keys/1) |> Enum.uniq()
        [{columns, rows}]
      else
        rows |> Enum.chunk_by(&Map.keys/1) |> Enum.map(&{Map.keys(hd(&1)), &1})
      end

    results =
      Enum.flat_map(batches, fn
        {[], rows} -> for _ <- rows, do: insert_rows(repo, q, adapter, [], [%{}], conflict)
        {columns, rows} -> [insert_rows(repo, q, adapter, columns, rows, conflict)]
      end)

    count = Enum.sum(for {count, _} <- results, do: count)
    rows = if q.returning, do: Enum.flat_map(results, &elem(&1, 1))
    {count, rows}
  end

  defp execute_mutation(q, repo, adapter) do
    {base, values} = mutation_sql(q, adapter)
    {where, params} = build_where(q, adapter, length(values) + 1)

    sql =
      if not is_nil(q.max_affected) do
        unless is_integer(q.max_affected) and q.max_affected >= 0 do
          raise ArgumentError, "Expected a non-negative max_affected"
        end

        {identity, columns} =
          case adapter do
            :sqlite ->
              id = sqlite_rowid(repo, q)
              {id, id}

            # A ctid is unique only within its physical partition.
            :postgres ->
              {"(tableoid, ctid)", "tableoid, ctid"}
          end

        candidates =
          "SELECT #{columns} FROM #{table_sql(q)}#{where}#{build_order(q.order_by)} LIMIT #{Integer.to_string(q.max_affected)}"

        "#{base} WHERE #{identity} IN (#{candidates})"
      else
        base <> where
      end

    execute_write(repo, q, adapter, sql, bind_params(values, adapter) ++ params)
  end

  # SQLite folds only ASCII letters in identifiers, even when quoted. PostgreSQL
  # preserves case in quoted identifiers. Use the same rule for every batch and target.
  defp write_column(key, adapter) when is_atom(key) or is_binary(key) do
    name = if is_atom(key), do: Atom.to_string(key), else: key
    if adapter == :sqlite, do: String.downcase(name, :ascii), else: name
  end

  defp write_row(row, default_to_null, adapter) do
    normalized = Map.new(row, fn {key, value} -> {write_column(key, adapter), value} end)
    if map_size(normalized) != map_size(row), do: raise(ArgumentError, "Duplicate write column")

    if default_to_null,
      do: normalized,
      else: Map.reject(normalized, fn {_, value} -> is_nil(value) end)
  end

  defp insert_rows(repo, q, adapter, columns, rows, conflict) do
    params = for row <- rows, col <- columns, do: Map.get(row, col)

    values =
      cond do
        columns == [] and adapter == :sqlite and conflict != nil ->
          # DEFAULT VALUES cannot carry an ON CONFLICT clause on SQLite.
          # A NULL rowid requests a fresh automatic id and preserves all defaults.
          "(#{sqlite_rowid(repo, q)}) VALUES (NULL)"

        columns == [] ->
          "DEFAULT VALUES"

        true ->
          width = length(columns)
          positions = Enum.with_index(columns, 1)

          slots =
            rows
            |> Enum.with_index()
            |> Enum.map_join(", ", fn {_, i} ->
              row =
                Enum.map_join(positions, ", ", fn {_, j} ->
                  placeholder(i * width + j, adapter)
                end)

              "(#{row})"
            end)

          "(#{join_idents(columns)}) VALUES #{slots}"
      end

    sql = "INSERT INTO #{table_sql(q)} #{values}" <> conflict_sql(columns, conflict)
    execute_write(repo, q, adapter, sql, bind_params(params, adapter))
  end

  defp conflict_target(_repo, %{type: :insert}, _adapter), do: nil

  defp conflict_target(repo, q, adapter) do
    ignore = q.upsert_opts[:ignore_duplicates]

    case q.upsert_opts[:on_conflict] do
      nil when ignore ->
        {true, []}

      nil ->
        case primary_key(repo, q, adapter) do
          [] ->
            raise ArgumentError,
                  "Upsert requires a primary key or an explicit :on_conflict target"

          keys ->
            {false, Enum.map(keys, &write_column(&1, adapter))}
        end

      [] ->
        raise ArgumentError, "Empty :on_conflict target"

      keys ->
        {ignore, Enum.map(List.wrap(keys), &write_column(&1, adapter))}
    end
  end

  defp primary_key(repo, q, :sqlite) do
    sqlite_columns(repo, q)
    |> Enum.filter(&(Enum.at(&1, 5) > 0))
    |> Enum.sort_by(&Enum.at(&1, 5))
    |> Enum.map(&Enum.at(&1, 1))
  end

  defp primary_key(repo, q, :postgres) do
    sql = """
    SELECT a.attname FROM pg_catalog.pg_index i
    JOIN pg_catalog.pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
    WHERE i.indrelid = $1::text::regclass AND i.indisprimary
      AND array_position(i.indkey, a.attnum) < i.indnkeyatts
    ORDER BY array_position(i.indkey, a.attnum)
    """

    for [name] <- repo.query!(sql, [table_sql(q)]).rows, do: name
  end

  defp conflict_sql(_, nil), do: ""
  defp conflict_sql(_, {true, []}), do: " ON CONFLICT DO NOTHING"

  defp conflict_sql(columns, {ignore, targets}) do
    updates = for col <- columns, col not in targets, do: quote_ident(col)
    prefix = " ON CONFLICT (#{join_idents(targets)}) DO "

    if ignore or updates == [] do
      prefix <> "NOTHING"
    else
      prefix <> "UPDATE SET " <> Enum.map_join(updates, ", ", &"#{&1} = excluded.#{&1}")
    end
  end

  defp sqlite_columns(repo, q) do
    db = if q.schema, do: quote_ident(q.schema) <> ".", else: ""
    repo.query!("PRAGMA #{db}table_xinfo(#{quote_ident(q.table)})", []).rows
  end

  defp sqlite_rowid(repo, q) do
    # A declared column can shadow a rowid alias and match more rows than the cap.
    columns = Enum.map(sqlite_columns(repo, q), &String.downcase(Enum.at(&1, 1)))

    Enum.find(~w(rowid _rowid_ oid), &(&1 not in columns)) ||
      raise ArgumentError, "No unshadowed SQLite rowid available for max_affected"
  end

  defp mutation_sql(%{type: :delete} = q, _adapter), do: {"DELETE FROM #{table_sql(q)}", []}

  defp mutation_sql(%{type: :update} = q, adapter) do
    {cols, values} = q.data |> write_row(true, adapter) |> Map.to_list() |> Enum.unzip()

    set =
      cols
      |> Enum.with_index(1)
      |> Enum.map_join(", ", fn {col, i} ->
        "#{quote_ident(col)} = #{placeholder(i, adapter)}"
      end)

    {"UPDATE #{table_sql(q)} SET #{set}", values}
  end

  defp execute_write(repo, q, adapter, sql, params) do
    fields = if q.select == ["*"], do: [], else: q.select

    returning =
      if q.returning,
        do: " RETURNING " <> select_columns(fields, &quote_returning_field/1),
        else: ""

    result = repo.query!(sql <> returning, params)

    # Exqlite can return mutation rows without column metadata.
    names =
      if adapter == :sqlite and q.returning and result.columns in [nil, []] do
        case fields do
          [] ->
            for [_, name, _, _, _, _, hidden] <- sqlite_columns(repo, q), hidden != 1, do: name

          _ ->
            Enum.map(fields, &(split_alias(&1) |> List.last()))
        end
      end

    returned_mutation(result, q.returning, names)
  end

  defp returned_mutation(%{num_rows: count}, false, _names), do: {count, nil}

  defp returned_mutation(%{columns: cols, rows: rows}, true, names) do
    cols = Enum.map(if(cols in [nil, []], do: names, else: cols), &returning_key/1)
    {length(rows), rows_to_maps(cols, rows)}
  end

  # Preserve existing atom projections without interning arbitrary identifiers.
  defp returning_key(column) do
    String.to_existing_atom(column)
  rescue
    ArgumentError -> column
  end

  defp mutation_result({count, rows}, q) do
    data =
      if q.returning and rows == [] and (q.single or q.maybe_single),
        do: [],
        else: mutation_data(count, rows)

    result = if is_nil(q.count), do: {:ok, data}, else: {:ok, data, count}
    handle_single(result, q)
  end

  defp mutation_data(count, rows) when rows in [[], nil], do: %{count: count}
  defp mutation_data(count, rows), do: %{count: count, data: rows}

  defp with_repo(%Conn{repo_module: repo, name: name}, fun) do
    previous = repo.put_dynamic_repo(name)

    try do
      fun.(repo)
    after
      repo.put_dynamic_repo(previous)
    end
  end

  defp run_select(q, repo, adapter) do
    columns =
      cond do
        q.head -> "NULL"
        q.explain_opts -> "1"
        q.select in [nil, ["*"]] -> "*"
        true -> select_columns(q.select)
      end

    table = table_sql(q)
    {where, params} = build_where(q, adapter)
    tail = where <> build_order(q.order_by) <> select_page(q, adapter)
    sql = "#{explain_prefix(q.explain_opts)}SELECT #{columns} FROM #{table}#{tail}"

    with {:ok, %{rows: rows, columns: cols}} <- repo.query(sql, params) do
      select_result(q, rows, cols, {table, where, params}, repo, adapter)
    end
  end

  defp select_page(%{head: true}, _adapter), do: ""

  defp select_page(%{limit: nil, offset: offset}, :sqlite) when is_integer(offset),
    do: " LIMIT -1 OFFSET " <> Integer.to_string(offset)

  defp select_page(q, _adapter),
    do: pagination_clause("LIMIT", q.limit) <> pagination_clause("OFFSET", q.offset)

  defp pagination_clause(_name, nil), do: ""
  defp pagination_clause(name, value), do: " " <> name <> " " <> Integer.to_string(value)

  defp explain_prefix(nil), do: ""

  defp explain_prefix(opts) do
    flags = for flag <- @explain_flags, opts[flag], do: String.upcase(Atom.to_string(flag))
    flags = if opts[:format] == :json, do: flags ++ ["FORMAT JSON"], else: flags
    if flags == [], do: "EXPLAIN ", else: "EXPLAIN (#{Enum.join(flags, ", ")}) "
  end

  defp select_columns(fields, quote_field \\ &quote_select_field/1),
    do: if(fields == [], do: "*", else: Enum.map_join(fields, ", ", quote_field))

  defp rows_to_maps(cols, rows), do: Enum.map(rows, &row_to_map(cols, &1))

  defp row_to_map(cols, row) when length(cols) == length(row),
    do: :maps.from_list(:lists.zip(cols, row))

  defp row_to_map(_, _),
    do:
      raise(
        ArgumentError,
        "Result column count differs from row width. Use query/3 for raw values."
      )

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
    if rows == [], do: header, else: header <> "\n" <> body
  end

  defp csv_line(row), do: Enum.map_join(row, ",", &csv_escape/1)
  defp csv_escape(nil), do: ""

  defp csv_escape(val) when is_binary(val) do
    if String.contains?(val, [",", "\"", "\n", "\r"]) do
      escaped = :binary.split(val, "\"", [:global]) |> Enum.join("\"\"")
      "\"" <> escaped <> "\""
    else
      val
    end
  end

  defp csv_escape(val), do: to_string(val)

  defp rows_to_geojson(keys, rows) do
    geom_key = Enum.find(keys, &(&1 in ["geometry", "geom", "geom_geojson"]))

    features =
      for row <- rows do
        {geometry, props} = Map.pop(row_to_map(keys, row), geom_key)
        geometry = if is_binary(geometry), do: Jason.decode!(geometry), else: geometry
        %{"type" => "Feature", "geometry" => geometry, "properties" => props}
      end

    %{"type" => "FeatureCollection", "features" => features}
  end

  defp handle_single({:error, _} = error, _q), do: error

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

    with {:ok, %{rows: rows}} <- repo.query(sql, params) do
      case rows do
        [[n]] when is_integer(n) -> {:ok, data, n}
        [[[%{"Plan" => %{"Plan Rows" => n}}]]] when is_integer(n) -> {:ok, data, n}
        _ -> {:error, %RuntimeError{message: "Unexpected count result"}}
      end
    end
  end

  # SQLite has no PostgreSQL planner estimates. Count all matches before pagination.
  defp count_sql(_, {table, where, params}, _, :sqlite),
    do: {"SELECT COUNT(*) FROM #{table}#{where}", params}

  defp count_sql(:exact, {table, where, params}, _, :postgres),
    do: {"SELECT COUNT(*) FROM #{table}#{where}", params}

  defp count_sql(mode, {table, where, params}, _, :postgres) when mode in [:planned, :estimated],
    do: {"EXPLAIN (FORMAT JSON) SELECT * FROM #{table}#{where}", params}

  # The same WHERE compiler serves reads, counts, and raw writes.
  defp build_where(query, adapter, first_param \\ 1)
  defp build_where(%{filters: [], not_filters: [], or_filters: []}, _, _), do: {"", []}

  defp build_where(q, adapter, first_param) do
    if q.type in [:update, :delete] do
      validate_group!(q.not_filters)

      # SQLite's approximate array and text-search SELECT fallbacks must never choose rows to mutate.
      if adapter == :sqlite, do: validate_group!(q.filters)
    end

    {plain, state} = compile_filters(q.filters, {[], first_param}, adapter)
    {negated, state} = compile_filters(q.not_filters, state, adapter)

    {groups, {params, _}} =
      Enum.map_reduce(q.or_filters, state, fn group, state ->
        filters = unwrap_group(group)
        if q.type in [:update, :delete], do: validate_group!(filters)
        {clauses, state} = compile_filters(filters, state, adapter)

        if clauses == [],
          do: {"1 = 0", state},
          else: {"(" <> Enum.join(clauses, " OR ") <> ")", state}
      end)

    clauses = plain ++ Enum.map(negated, &"NOT (#{&1})") ++ groups
    {" WHERE " <> Enum.join(clauses, " AND "), bind_params(Enum.reverse(params), adapter)}
  end

  # Exqlite otherwise binds boolean atoms as the text "true" or "false".
  defp bind_params(params, :sqlite) do
    Enum.map(params, fn
      true -> 1
      false -> 0
      value -> value
    end)
  end

  defp bind_params(params, _), do: params

  defp compile_filters(filters, state, adapter) do
    Enum.map_reduce(filters, state, fn filter, {params, idx} ->
      {sql, values, next_idx} = filter_to_sql(filter, idx, adapter)
      {sql, {Enum.reverse(values, params), next_idx}}
    end)
  end

  # Referenced-table options are retained on the query, but SQL targets its main table.
  defp unwrap_group({group, referenced_table: _}), do: group
  defp unwrap_group(group), do: group

  @comparisons [eq: "=", neq: "!=", gt: ">", lt: "<", gte: ">=", lte: "<="]
  @patterns [like: "LIKE", nlike: "NOT LIKE", ilike: "ILIKE", nilike: "NOT ILIKE"]
  @array_ops [cs: "@>", cd: "<@", ov: "&&"]
  @range_ops [sl: "<<", sr: ">>", nxr: "&<", nxl: "&>", adj: "-|-"]
  @search_ops [
    fts: "plainto_tsquery",
    plfts: "plainto_tsquery",
    phfts: "phraseto_tsquery",
    wfts: "websearch_to_tsquery"
  ]
  @search_names Keyword.keys(@search_ops)
  @sql_ops Map.new(@comparisons ++ @patterns ++ @array_ops ++ @range_ops)
  @sqlite_ops %{ilike: "LIKE", nilike: "NOT LIKE", cd: "=", ov: "="}

  # Only exact predicates are safe in SQLite writes and grouped mutations.
  @basic_ops Keyword.keys(@comparisons ++ @patterns) ++ [:is, :in]
  defp validate_group!(filters) do
    for {op, _, _} <- filters, op not in @basic_ops do
      raise ArgumentError, "Unsupported filter operator for this write: #{inspect(op)}"
    end
  end

  defp filter_to_sql({:is, col, val}, idx, adapter) do
    val = if adapter == :sqlite and val == :unknown, do: nil, else: val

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
      :error -> comparison_sql(:eq, col, val, idx, adapter)
    end
  end

  defp filter_to_sql({:in, _col, []}, idx, _adapter), do: {"1 = 0", [], idx}

  defp filter_to_sql({:in, col, values}, idx, adapter) do
    {slots, next} =
      Enum.map_reduce(values, idx, fn _, i -> {placeholder(i, adapter), i + 1} end)

    {"#{quote_ident(col)} IN (#{Enum.join(slots, ", ")})", values, next}
  end

  # Generic filter/4 stores a bare column. Typed builders carry the configuration too.
  defp filter_to_sql({op, field, text}, idx, adapter) when op in @search_names do
    {col, config} = if is_tuple(field), do: field, else: {field, "english"}

    if adapter == :sqlite do
      comparison_sql(:like, col, "%#{text}%", idx, adapter)
    else
      func = Keyword.fetch!(@search_ops, op)
      config_slot = placeholder(idx, adapter) <> "::text::regconfig"
      query_slot = placeholder(idx + 1, adapter)

      sql =
        "to_tsvector(#{config_slot}, #{quote_ident(col)}) @@ #{func}(#{config_slot}, #{query_slot})"

      {sql, [config, text], idx + 2}
    end
  end

  defp filter_to_sql({:cs, _col, []}, idx, :sqlite), do: {"1 = 1", [], idx}

  defp filter_to_sql({:cs, col, values}, idx, :sqlite) do
    filters = Enum.map(values, &{:like, col, "%#{inspect(&1)}%"})
    {clauses, {params, next_idx}} = compile_filters(filters, {[], idx}, :sqlite)
    {"(" <> Enum.join(clauses, " AND ") <> ")", Enum.reverse(params), next_idx}
  end

  defp filter_to_sql({op, col, val}, idx, adapter),
    do: comparison_sql(op, col, val, idx, adapter)

  defp comparison_sql(op, col, val, idx, adapter) do
    sql_op =
      if adapter == :sqlite,
        do: Map.get(@sqlite_ops, op) || sql_operator(op),
        else: sql_operator(op)

    {"#{quote_ident(col)} #{sql_op} #{placeholder(idx, adapter)}", [val], idx + 1}
  end

  defp sql_operator(op) do
    Map.get_lazy(@sql_ops, op, fn ->
      raise ArgumentError, "Unsupported filter operator: #{inspect(op)}"
    end)
  end

  defp placeholder(_idx, :sqlite), do: "?"
  defp placeholder(idx, _), do: "$" <> Integer.to_string(idx)

  defp build_order([]), do: ""
  defp build_order(order), do: " ORDER BY " <> Enum.map_join(order, ", ", &order_field/1)
  defp order_field({clause, referenced_table: _}), do: order_field(clause)
  defp order_field({dir, col}), do: sort_column(dir, col)
  defp order_field({dir, col, opts}), do: sort_column(dir, col) <> nulls_sql(opts)
  defp sort_column(dir, col), do: "#{quote_ident(col)} #{direction_sql(dir)}"

  defp direction_sql(:asc), do: "ASC"
  defp direction_sql(:desc), do: "DESC"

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

  # Preserve SQL literals, quoted identifiers, comments and identifier suffixes.
  # SQLite's ?NNN binds by slot, including repeated and out-of-order references.
  defp normalize_placeholders(sql, :sqlite) do
    slots = ~r"""
    (?:
      '(?:''|[^'])*' | "(?:""|[^"])*" | `(?:``|[^`])*` | \[[^\]]*\]
      | --[^\n]* | /\*.*?(?:\*/|\z) | [a-zA-Z_\x80-\xff][\w$\x80-\xff]*
    )(*SKIP)(*F) | \$(\d+)(?![\w$\x80-\xff])
    """xs

    Regex.replace(slots, sql, fn _, index -> "?" <> index end)
  end

  defp normalize_placeholders(sql, _), do: sql

  defp quote_ident(ident) when is_atom(ident), do: quote_ident(Atom.to_string(ident))

  defp quote_ident(ident) when is_binary(ident) do
    escaped = :binary.split(ident, "\"", [:global]) |> Enum.join("\"\"")
    "\"" <> escaped <> "\""
  end

  defp split_alias(col) when is_atom(col), do: [Atom.to_string(col)]
  defp split_alias(col), do: col |> String.split(" AS ", parts: 2) |> Enum.map(&String.trim/1)
  defp join_idents(cols, sep \\ ", "), do: Enum.map_join(cols, sep, &quote_ident/1)
  defp quote_returning_field(col), do: col |> split_alias() |> join_idents(" AS ")

  # Preserve raw expressions in string projections (e.g. count(*)).
  defp quote_select_field(col) when is_atom(col), do: quote_ident(col)

  defp quote_select_field(col) when is_binary(col) do
    case split_alias(col) do
      [source, label] ->
        field = if count_all?(source), do: source, else: quote_ident(source)
        field <> " AS " <> quote_ident(label)

      [_] ->
        if Regex.match?(~r/^[A-Za-z_][A-Za-z0-9_\.]*$/, col), do: quote_ident(col), else: col
    end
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
    contained_by: :cd,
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
  defp normalize_operator(op) do
    op = if is_binary(op), do: String.to_existing_atom(op), else: op
    Map.get(@aliases, op, op)
  end
end
