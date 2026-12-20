defmodule NexDbRuntimeProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.{Query, Conn}
  alias NexBase.Repo.Postgres

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../nex_base/lib/nex_base.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = form <- body do
    {name, _, _} =
      case head do
        {:when, _, [call | _]} -> call
        call -> call
      end

    if name in [
         :handle_single,
         :cardinality_error,
         :unwrap_result,
         :select_page,
         :pagination_clause,
         :rows_to_maps,
         :row_to_map,
         :rows_to_geojson,
         :transaction_result
       ] do
      Code.eval_quoted(form, [], __ENV__)
    end
  end

  laws "typed results", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Kernel)
    cutoff(RuntimeError)

    law(rollback_decision(reason),
      ensures:
        transaction_result({:error, reason}, fn r -> {:rolled_back, r} end) ===
          {:rolled_back, reason},
      proof: ~LEAN"""
      refine ⟨10, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(success_decision(value),
      ensures: transaction_result({:ok, value}, fn _ -> :bad end) === {:ok, value},
      proof: ~LEAN"""
      refine ⟨10, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(plain_result(row),
      ensures: unwrap_result({:ok, row}) === row,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(counted_result(row, n),
      ensures: unwrap_result({:ok, row, n}) === {row, n},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(list_success(row),
      ensures: handle_single({:ok, [row]}, %Query{single: true}) === {:ok, row},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(untouched(row),
      ensures: handle_single({:ok, row}, %Query{}) === {:ok, row},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(single_error(reason),
      ensures: handle_single({:error, [reason]}, %Query{single: true}) === {:error, [reason]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  laws "page suffixes", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    law(unbounded(name), ensures: pagination_clause(name, nil) === "", proof: ~LEAN"rfl")

    law(head_takes_precedence(left, right),
      ensures: select_page(%Query{head: true, limit: left, offset: right}, :sqlite) === "",
      proof: ~LEAN"rfl"
    )

    law(sqlite_offset(offset),
      requires: is_integer(offset),
      ensures:
        select_page(%Query{offset: offset}, :sqlite) ===
          " LIMIT -1 OFFSET " <> Integer.to_string(offset),
      proof: ~LEAN"""
      cases offset <;> simp [«sqlite_offset:requires/1»] at requires
      rename_i y
      let b (ls : List UInt8) := Lynx.Term.bitstring ⟨ls.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let digits (n : Int) := b (Lynx.Conversions.signedRadix 10 n)
      let seg (v : Lynx.Term) := Lynx.Term.Bitstring.binarySegment v (.atom "all") 8
      let app := Lynx.Term.Bitstring.append
      let offset := do
        let v ← seg (digits y)
        app (b [32,76,73,77,73,84,32,45,49,32,79,70,70,83,69,84,32]) v
      change (do let l ← offset; let r ← offset; Erlang.erlang.«=:=/2» l r) = _
      simp only [offset,seg, digits, b, app, Lynx.Term.Bitstring.binarySegment_aligned, bind, Except.bind, Lynx.Term.Bitstring.append_bytes]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(postgres_offset(offset),
      requires: is_integer(offset),
      ensures:
        select_page(%Query{offset: offset}, :postgres) === " OFFSET " <> Integer.to_string(offset),
      proof: ~LEAN"""
      cases offset <;> simp [«postgres_offset:requires/1»] at requires
      rename_i y
      let b (ls : List UInt8) := Lynx.Term.bitstring ⟨ls.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let digits (n : Int) := b (Lynx.Conversions.signedRadix 10 n)
      let seg (v : Lynx.Term) := Lynx.Term.Bitstring.binarySegment v (.atom "all") 8
      let app := Lynx.Term.Bitstring.append
      let clause (field : List UInt8) (n : Int) := do
        let t ← (do
          let u ← (do
            let v ← seg (digits n)
            app (b [32]) v)
          app (b field) u)
        app (b [32]) t
      let offset := clause [79,70,70,83,69,84] y
      let expected := do
        let v ← seg (digits y)
        app (b [32,79,70,70,83,69,84,32]) v
      change (do
        let l ← (do
          let off ← offset
          let tail ← seg off
          app (b []) tail)
        let r ← expected
        Erlang.erlang.«=:=/2» l r) = _
      simp only [offset,expected,clause,seg, digits, b, app, Lynx.Term.Bitstring.binarySegment_aligned, bind, Except.bind, Lynx.Term.Bitstring.append_bytes]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(explicit_page(limit, offset),
      requires: is_integer(limit) and is_integer(offset),
      ensures:
        select_page(%Query{limit: limit, offset: offset}, :sqlite) ===
          " LIMIT " <> Integer.to_string(limit) <> " OFFSET " <> Integer.to_string(offset),
      proof: ~LEAN"""
      cases limit <;> simp [«explicit_page:requires/2»] at requires
      cases offset <;> simp at requires
      rename_i x y
      let b (ls : List UInt8) := Lynx.Term.bitstring ⟨ls.toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let digits (n : Int) := b (Lynx.Conversions.signedRadix 10 n)
      let seg (v : Lynx.Term) := Lynx.Term.Bitstring.binarySegment v (.atom "all") 8
      let app := Lynx.Term.Bitstring.append
      let clause (field : List UInt8) (n : Int) := do
        let t ← (do
          let u ← (do
            let v ← seg (digits n)
            app (b [32]) v)
          app (b field) u)
        app (b [32]) t
      let offset := clause [79,70,70,83,69,84] y
      let expected := do
        let v ← seg (digits y)
        app (b [32,79,70,70,83,69,84,32]) v
      change (do
        let l ← (do
          let lim ← clause [76,73,77,73,84] x
          let off ← offset
          let head ← seg lim
          let tail ← seg off
          app head tail)
        let r ← (do
          let tail' ← (do
            let val ← seg (digits x)
            let e ← expected
            app val e)
          app (b [32,76,73,77,73,84,32]) tail')
        Erlang.erlang.«=:=/2» l r) = _
      simp only [offset,expected,clause,seg, digits, b, app, Lynx.Term.Bitstring.binarySegment_aligned, bind, Except.bind, Lynx.Term.Bitstring.append_bytes,List.append_assoc]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  for {:defp, _, [{:when, _, [{:csv_escape, _, _}, _]}, _]} = form <- body,
      do: Code.eval_quoted(form, [], __ENV__)

  laws "CSV quoting", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(&String.Chars.to_string/1)
    cutoff(Enumerable)
    cutoff(Stream.Reducers)
    cutoff(Regex)
    cutoff(ArgumentError)
    cutoff(Kernel)
    cutoff(Exception)

    law(escaped(quoted),
      requires: is_boolean(quoted),
      ensures:
        csv_escape(if(quoted, do: "a\"b", else: "a,b")) ===
          if(quoted, do: "\"a\"\"b\"", else: "\"a,b\""),
      proof: ~LEAN"""
      refine ⟨12, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases quoted <;> simp [«escaped:requires/1»] at requires
      rename_i flag
      by_cases yes : flag = "true"
      · subst flag; rfl
      · have no := requires yes
        subst flag; rfl
      """
    )
  end

  [predicate] =
    for {:def, _,
         [
           {:when, _, [{:sql, _, _} | _]},
           [
             do: {:with_repo, _, [_, {:fn, _, [{:->, _, [_, {:__block__, _, stmts}]}]}]},
             rescue: _
           ]
         ]} <- body do
      {:if, _, [test, [do: {{:., _, [_, :transaction]}, _, [_]}, else: _]]} = List.last(stmts)
      # The Erlang regular-expression and Elixir case conversion engines stay
      # outside Lynx. Verify the adapter gate and literal search after folding.
      {:and, meta,
       [
         adapter,
         {contains, line,
          [{{:., _, [{:__aliases__, _, [:String]}, :upcase]}, _, [sql, :ascii]}, token]}
       ]} = test

      {:and, meta, [adapter, {contains, line, [sql, token]}]}
    end

  [expr] =
    for {:defp, _, [{:fetch_one, _, _}, [do: {:__block__, _, stmts}]]} <- body do
      [cast, _, {:=, _, [{:q, _, _}, reset]}, {:case, _, [{:run, _, [{:q, _, _}]}, _]}] = stmts
      {:__block__, [], [cast, reset]}
    end

  Code.eval_quoted(
    quote do
      defp guard_sql(var!(conn), var!(sql)), do: unquote(predicate)
      defp fetch_scope(var!(q)), do: unquote(expr)
    end,
    [],
    __ENV__
  )

  defp scope(q),
    do:
      {q.table, q.schema, q.conn, q.filters, q.offset, q.limit, q.type, q.count, q.csv, q.head,
       q.geojson, q.explain_opts, q.throw_on_error, q.single, q.maybe_single}

  laws "row fetch", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    law(clear_formats(table, schema, conn, filters, offset, csv, head, geo, explain, count),
      ensures:
        scope(
          fetch_scope(%Query{
            type: :delete,
            table: table,
            schema: schema,
            conn: conn,
            filters: filters,
            offset: offset,
            count: count,
            csv: csv,
            head: head,
            geojson: geo,
            explain_opts: explain,
            throw_on_error: true,
            single: true,
            maybe_single: true
          })
        ) ===
          {table, schema, conn, filters, offset, 2, :select, nil, false, false, false, nil, false,
           false, false},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(page_bound(limit),
      requires: is_integer(limit),
      ensures: fetch_scope(%Query{limit: limit}).limit === min(limit, 2),
      proof: ~LEAN"""
      cases limit <;> simp [«page_bound:requires/1»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  laws "raw SQL guard", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(:unicode)
    cutoff(String.Unicode)
    cutoff(Regex)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(Kernel)

    law(postgres_passthrough(sql),
      ensures: guard_sql(%Conn{adapter: :postgres}, sql) === false,
      proof: ~LEAN"rfl"
    )

    law(sqlite_guard(quoted),
      requires: is_boolean(quoted),
      ensures:
        guard_sql(%Conn{adapter: :sqlite}, if(quoted, do: "RETURNING *", else: "SELECT 1")) ===
          quoted,
      proof: ~LEAN"""
      cases quoted <;> simp [«sqlite_guard:requires/1»] at requires
      rename_i flag
      by_cases yes : flag = "true"
      · subst flag; rfl
      · have no := requires yes
        subst flag; rfl
      """
    )
  end

  # Observe the selected branch before argument error construction.
  for {:defp, _, [head, [do: expression]]} <- body,
      call = if(elem(head, 0) == :when, do: hd(elem(head, 2)), else: head),
      elem(call, 0) == :row_to_map do
    terminal =
      case expression do
        {:raise, _, [{:__aliases__, _, [:ArgumentError]}, _]} -> :invalid_width
        {{:., _, [:maps, :from_list]}, _, _} -> :convert
      end

    renamed =
      Macro.prewalk(head, fn
        {:row_to_map, meta, params} -> {:row_shape, meta, params}
        expr -> expr
      end)

    Code.eval_quoted({:defp, [], [renamed, [do: terminal]]}, [], __ENV__)
  end

  laws "metadata" do
    law(missing_names(value),
      ensures: row_shape([], [value]) === :invalid_width,
      proof: ~LEAN"rfl"
    )

    law(short_row(x, y, value),
      ensures: row_shape([x, y], [value]) === :invalid_width,
      proof: ~LEAN"rfl"
    )

    law(valid_names(col, value),
      ensures: row_shape([col], [value]) === :convert,
      proof: ~LEAN"rfl"
    )
  end

  laws "columns", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(Stream.Reducers)
    cutoff(Regex)
    cutoff(&String.replace/3)
    cutoff(ArgumentError)
    cutoff(Kernel)
    cutoff(Exception)
    cutoff(Jason)

    law(maps(a, b),
      ensures: row_to_map(["x", "y"], [a, b]) === %{"x" => a, "y" => b},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(no_geometry(value),
      ensures:
        rows_to_geojson(["name"], [[value]]) === %{
          "type" => "FeatureCollection",
          "features" => [
            %{"type" => "Feature", "geometry" => nil, "properties" => %{"name" => value}}
          ]
        },
      proof: ~LEAN"""
      refine ⟨10, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  source = fn name ->
    [statements] =
      for {kind, _, [{^name, _, _}, [do: {:__block__, _, statements}]]} <- body,
          kind in [:def, :defp],
          do: statements

    List.last(statements)
  end

  csv = source.(:rows_to_csv)
  {:with, _, [{:<-, _, [pattern, _]}, clauses]} = source.(:attach_count)
  {:case, _, [_, rpc_cases]} = source.(:rpc)

  {{:., _, [{:__aliases__, _, [:Regex]}, :replace]}, _,
   [_, _, {:fn, _, [{:->, _, [[_, _], slot]}]}]} = source.(:normalize_placeholders)

  Code.eval_quoted(
    quote do
      defp csv_result(var!(header), var!(rows), var!(body)), do: unquote(csv)

      defp count_result(var!(data), result) do
        with unquote(pattern) <- result do
          unquote(clauses[:do])
        end
      end

      defp rpc_result(result, var!(opts)), do: case(result, unquote(rpc_cases))
      defp sqlite_slot(var!(index)), do: unquote(slot)
    end,
    [],
    __ENV__
  )

  laws "driver count results" do
    cutoff(RuntimeError)

    law(no_csv_rows(header, body),
      ensures: csv_result(header, [], body) === header,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(empty_csv_row(row),
      ensures: csv_result("value", [row], "") === "value\n",
      proof: ~LEAN"rfl"
    )

    law(csv_data(row, body),
      requires: is_binary(body),
      ensures: csv_result("value", [row], body) === "value\n" <> body,
      proof: ~LEAN"""
      cases body <;> simp [«csv_data:requires/2»] at requires
      subst_vars
      simp only [«csv_data:ensures/2», «csv_result/3», Lynx.Term.Bitstring.binarySegment_aligned]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(count_error(reason, data),
      ensures: count_result(data, {:error, reason}) === {:error, reason},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(exact_count(data, n),
      requires: is_integer(n),
      ensures: count_result(data, {:ok, %{rows: [[n]]}}) === {:ok, data, n},
      proof: ~LEAN"""
      cases n <;> simp [«exact_count:requires/2»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(plan_count(data, n),
      requires: is_integer(n),
      ensures:
        count_result(data, {:ok, %{rows: [[[%{"Plan" => %{"Plan Rows" => n}}]]]}}) ===
          {:ok, data, n},
      proof: ~LEAN"""
      cases n <;> simp [«plan_count:requires/2»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(invalid_count(data),
      ensures: elem(count_result(data, {:ok, %{rows: []}}), 0) === :error,
      proof: ~LEAN"rfl"
    )

    law(numbered(index),
      requires: is_binary(index),
      ensures: sqlite_slot(index) === "?" <> index,
      proof: ~LEAN"""
      cases index <;> simp [«numbered:requires/1»] at requires
      subst_vars
      simp only [«numbered:ensures/1», «sqlite_slot/1», Lynx.Term.Bitstring.binarySegment_aligned]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  laws "RPC results" do
    cutoff(&Enum.map/2)
    cutoff(&Access.fetch/2)
    cutoff(RuntimeError)
    cutoff(Kernel.Utils)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(Kernel)

    law(rpc_error(reason, opts),
      ensures: rpc_result({:error, reason}, opts) === {:error, reason},
      proof: ~LEAN"""
      refine ⟨10, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(rpc_head(a, b, cols),
      ensures:
        rpc_result({:ok, %{rows: [a, b], columns: cols}}, head: true, count: true) ===
          {:ok, nil, 2},
      proof: ~LEAN"""
      refine ⟨10, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  for {:defp, _, [{:with_repo, _, _}, _]} = form <- body do
    fixed =
      Macro.prewalk(form, fn
        {:., meta, [{:repo, _, _}, :put_dynamic_repo]} ->
          {:., meta, [Postgres, :put_dynamic_repo]}

        node ->
          node
      end)

    Code.eval_quoted(fixed, [], __ENV__)
  end

  [transaction] =
    for {:def, _, [{:when, _, [{:transaction, _, _} | _]}, [do: {:__block__, _, [_, call]}]]} <-
          body,
        do: call

  {:with_repo, _,
   [
     _,
     {:fn, _,
      [
        {:->, _,
         [
           _,
           {:__block__, _,
            [put, {:try, _, [[do: {{:., _, [_, :transaction]}, _, _}, after: restore]]}]}
         ]}
      ]}
   ]} = transaction

  [{:@, _, [{:transaction_conn, _, [{{:__MODULE__, _, _}, :transaction_conn}]}]}] =
    for {:@, _, [{:transaction_conn, _, _}]} = attr <- body, do: attr

  @transaction_conn {NexBase, :transaction_conn}
  Code.eval_quoted(
    quote do
      defp scoped(var!(conn), work) do
        unquote(put)

        try do
          work.()
        after
          unquote(restore)
        end
      end
    end,
    [],
    __ENV__
  )

  defp nested do
    parent = self()

    spawn(fn ->
      result =
        scoped(:outer, fn ->
          val = scoped(:inner, fn -> Process.get(@transaction_conn) end)
          {val, Process.get(@transaction_conn)}
        end)

      send(parent, {result, Process.get(@transaction_conn)})
    end)

    receive do
      observed -> observed === {{:inner, :outer}, nil}
    end
  end

  defp fail_scope do
    parent = self()

    spawn(fn ->
      Postgres.put_dynamic_repo(:outer)

      try do
        with_repo(%Conn{repo_module: Postgres, name: :inner}, fn _ ->
          throw(Postgres.get_dynamic_repo())
        end)
      catch
        value -> send(parent, {value, Postgres.get_dynamic_repo()})
      end
    end)

    receive do
      observed -> observed === {:inner, :outer}
    end
  end

  defp dynamic do
    parent = self()
    Postgres.put_dynamic_repo(:parent)

    spawn(fn ->
      Postgres.put_dynamic_repo(:old)

      val =
        with_repo(%Conn{repo_module: Postgres, name: :new}, fn _ ->
          Postgres.get_dynamic_repo()
        end)

      send(parent, val === :new and Postgres.get_dynamic_repo() === :old)
    end)

    receive do
      ok -> ok and Postgres.get_dynamic_repo() === :parent
    end
  end

  laws "Ecto dynamic repo" do
    law(affinity, ensures: nested(), proof: ~LEAN"lynx_check (depth := 8)")
    law(on_throw, ensures: fail_scope(), proof: ~LEAN"lynx_check (depth := 8)")
    law(restored, ensures: dynamic(), proof: ~LEAN"lynx_check (depth := 4)")
  end
end
