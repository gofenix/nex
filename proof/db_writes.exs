defmodule NexDbWritesTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, source}]]} =
    Path.expand("../nex_base/lib/nex_base.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = form <- source do
    {name, _, _} =
      case head do
        {:when, _, [call | _]} -> call
        _ -> head
      end

    if name in [
         :quote_ident,
         :join_idents,
         :table_sql,
         :mutation_sql,
         :write_row,
         :write_column,
         :conflict_sql,
         :placeholder,
         :bind_params
       ] do
      Code.eval_quoted(form, [], __ENV__)
    end
  end

  lift = fn name, params, body ->
    args = Enum.map(params, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: body]]}, [], __ENV__)
  end

  # Use the exact production transaction condition, including SQLite's implicit RETURNING.
  [{:__block__, _, [normalize, _, {:if, _, [condition, _]}]}] =
    for {:defp, _, [{:run_mutation, _, _}, [do: expr]]} <- source, do: expr

  lift.(:transaction?, [:q, :adapter], {:__block__, [], [normalize, condition]})

  # Observe which transaction response reaches rollback. The repo itself is external.
  [mutate] = for {:defp, _, [{:run_mutation, _, _}, [do: expr]]} <- source, do: expr

  [decision] =
    Macro.prewalker(mutate)
    |> Enum.filter(&match?({:case, _, [{{:., _, [{:run, _, _}]}, _, []}, _]}, &1))

  {decision, 1} =
    Macro.prewalk(decision, 0, fn
      {{:., _, [{:run, _, _}]}, _, []}, count ->
        {Macro.var(:response, nil), count}

      {{:., _, [{:repo, _, _}, :rollback]}, _, [reason]}, count ->
        {{:rollback, reason}, count + 1}

      node, count ->
        {node, count}
    end)

  lift.(:decision, [:response], decision)

  [sql_write] = for {:defp, _, [{:execute_mutation, _, _}, [do: expr]]} <- source, do: expr

  [{:unless, _, [predicate, _]}] =
    Enum.filter(Macro.prewalker(sql_write), &match?({:unless, _, _}, &1))

  lift.(:valid_cap, [:q], predicate)

  # Replace only the database-backed catalog lookup with its returned list.
  [_, target] = for {:defp, _, [{:conflict_target, _, _}, [do: expr]]} <- source, do: expr

  {target, 1} =
    Macro.prewalk(target, 0, fn
      {:primary_key, _, [{:repo, _, _}, {:q, _, _}, {:adapter, _, _}]}, hits ->
        {Macro.var(:keys, nil), hits + 1}

      node, hits ->
        {node, hits}
    end)

  lift.(:target, [:keys, :q, :adapter], target)

  # The query sink becomes its {SQL, binds} input. Supply compiled filter and order
  # fragments and SQLite's discovered rowid, preserving all write-side assembly.
  for {:defp, _, [{name, _, args}, [do: expr]]} <- source,
      name in [:execute_mutation, :insert_rows] do
    {body, hits} =
      Macro.prewalk(expr, [], fn
        {:sqlite_rowid, _, [{:repo, _, _}, {:q, _, _}]}, hits ->
          {Macro.var(:rowid, nil), [:rowid | hits]}

        {:build_where, _, [{:q, _, _}, {:adapter, _, _}, first]}, hits ->
          {{:{}, [], [Macro.var(:where, nil), Macro.var(:params, nil), first]}, [:where | hits]}

        {:=, meta, [{{:where, _, _}, {:params, _, _}}, {:build_where, _, _} = call]}, hits ->
          {{:=, meta,
            [
              {:{}, [],
               [Macro.var(:where, nil), Macro.var(:params, nil), Macro.var(:first, nil)]},
              call
            ]}, hits}

        {:build_order, _, [{{:., _, [{:q, _, _}, :order_by]}, _, []}]}, hits ->
          {Macro.var(:order, nil), [:order | hits]}

        {:execute_write, _, [{:repo, _, _}, {:q, _, _}, {:adapter, _, _}, sql, params]}, hits ->
          {if(name == :execute_mutation,
             do: {:{}, [], [sql, params, Macro.var(:first, nil)]},
             else: {sql, params}
           ), [:write | hits]}

        node, hits ->
          {node, hits}
      end)

    case {name, hits} do
      {:execute_mutation, [:write, :order, :rowid, :where]} ->
        lift.(:mutation, [:q, :rowid, :adapter, :where, :params, :order], body)

      {:insert_rows, [:write, :rowid]} ->
        lift.(:insert, [:rowid | Enum.map(tl(args), &elem(&1, 0))], body)
    end
  end

  [{0, nil}, {:__block__, _, [_, _, {:=, _, [_, grouping]}, results | flatten]}] =
    for {:defp, _, [{:when, _, [{:execute_mutation, _, _}, _]}, [do: expr]]} <- source, do: expr

  # Hoist Map.keys/1 to the boundary of each normalized row. Only singleton
  # maps are used here so no map iteration order is assumed.
  defp observed(row), do: {Map.keys(row), row}

  {grouping, 3} =
    Macro.prewalk(grouping, 0, fn
      {{:., _, [{:__aliases__, _, [:Map]}, :keys]}, _, [row]}, n ->
        {{:elem, [], [row, 0]}, n + 1}

      {:&, _, [{:/, _, [{{:., _, [{:__aliases__, _, [:Map]}, :keys]}, _, []}, 1]}]}, n ->
        {quote(do: &elem(&1, 0)), n + 1}

      node, n ->
        {node, n}
    end)

  lift.(:grouping, [:q, :rows], grouping)

  # Observe calls made to the insert sink as (columns, rows) pairs.
  {results, 2} =
    Macro.prewalk(results, 0, fn
      {:insert_rows, _, [_, _, _, columns, rows, _]}, n -> {{columns, rows}, n + 1}
      node, n -> {node, n}
    end)

  {:=, _, [_, calls]} = results
  lift.(:calls, [:batches], calls)
  lift.(:finish, [:q, :results], {:__block__, [], flatten})

  laws "insert batching", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff_impls(Enumerable, except: [List])
    cutoff(ArgumentError)
    cutoff(&Kernel.inspect/1)
    cutoff(Range)
    cutoff(Exception)
    cutoff(RuntimeError)

    law(adjacent(a, b, c, d),
      ensures:
        grouping(%{default_to_null: false}, [
          observed(%{"x" => a}),
          observed(%{"x" => b}),
          observed(%{"y" => c}),
          observed(%{"x" => d})
        ]) ===
          [
            {["x"], [{["x"], %{"x" => a}}, {["x"], %{"x" => b}}]},
            {["y"], [{["y"], %{"y" => c}}]},
            {["x"], [{["x"], %{"x" => d}}]}
          ],
      proof: ~LEAN"""
      refine ⟨28, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      simp only [Lynx.apply, «adjacent:ensures/4»,  pure_bind, «observed/1», Erlang.maps.«keys/1», Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(combined(a, b, c),
      ensures:
        grouping(%{default_to_null: true}, [
          observed(%{"x" => a}),
          observed(%{"y" => b}),
          observed(%{"x" => c})
        ]) ===
          [{["x", "y"], [{["x"], %{"x" => a}}, {["y"], %{"y" => b}}, {["x"], %{"x" => c}}]}],
      proof: ~LEAN"""
      refine ⟨28, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      simp only [Lynx.apply, «combined:ensures/3»,  pure_bind, «observed/1», Erlang.maps.«keys/1», Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(default_calls(a, b),
      ensures:
        calls([{[:x], [a]}, {[], [%{}, %{}]}, {[:x], [b]}]) === [
          {[:x], [a]},
          {[], [%{}]},
          {[], [%{}]},
          {[:x], [b]}
        ],
      proof: ~LEAN"""
      refine ⟨28, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(ignored(a, b, c),
      ensures: finish(%{returning: true}, [{2, [a, b]}, {0, []}, {1, [c]}]) === {3, [a, b, c]},
      proof: ~LEAN"""
      refine ⟨28, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(count_only(a, b, c),
      ensures: finish(%{returning: false}, [{2, a}, {0, b}, {1, c}]) === {3, nil},
      proof: ~LEAN"""
      refine ⟨28, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  laws "write SQL and transaction gates",
    options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(&Kernel.inspect/1)
    cutoff(String.Unicode)
    cutoff(Range)
    cutoff(&String.Chars.to_string/1)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(RuntimeError)

    law(rollback(reason),
      ensures: decision({:error, reason}) === {:rollback, reason},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(commit(result, count),
      ensures: decision({:ok, result, count}) === {:ok, result, count},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(limit(n),
      requires: is_integer(n),
      ensures: valid_cap(%{max_affected: n}) === n >= 0,
      proof: ~LEAN"""
      cases n <;> simp [«limit:requires/1»] at requires
      rename_i x
      change (do
        let a ← Erlang.erlang.«>=/2» (.integer x) (.integer 0)
        let b ← Erlang.erlang.«>=/2» (.integer x) (.integer 0)
        Erlang.erlang.«=:=/2» a b) = Except.ok Lynx.Term.true
      by_cases h : x >= 0 <;> simp [h]
      """
    )

    law(implicit_target(),
      ensures:
        target(["K"], %{upsert_opts: [ignore_duplicates: false]}, :postgres) === {false, ["K"]},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(explicit_target(keys),
      ensures:
        target(keys, %{upsert_opts: [ignore_duplicates: false, on_conflict: "id"]}, :postgres) ===
          {false, ["id"]},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(bind_order(a, b, c),
      ensures:
        insert(
          nil,
          %{schema: nil, table: "t"},
          :postgres,
          ["x", "y"],
          [%{"x" => a, "y" => b}, %{"y" => c}],
          nil
        ) === {"INSERT INTO \"t\" (\"x\", \"y\") VALUES ($1, $2), ($3, $4)", [a, b, nil, c]},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(reject_non_integer(n),
      requires: not is_integer(n),
      ensures: not valid_cap(%{max_affected: n}),
      proof: ~LEAN"""
      cases n <;> try rfl
      change Except.ok Lynx.Term.false = Except.ok (ε := Lynx.Exception) Lynx.Term.true at requires
      simp [Lynx.Term.false, Lynx.Term.true] at requires
      """
    )

    law(quoted(),
      ensures: quote_ident("a\"b") === "\"a\"\"b\"",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(scoped(),
      ensures: table_sql(%{schema: "a", table: "b"}) === "\"a\".\"b\"",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(delete(),
      ensures:
        mutation_sql(%{type: :delete, schema: nil, table: "b"}, :sqlite) ===
          {"DELETE FROM \"b\"", []},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(non_key_update(),
      ensures:
        conflict_sql(["id", "t"], {false, ["id"]}) ===
          " ON CONFLICT (\"id\") DO UPDATE SET \"t\" = excluded.\"t\"",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(bulk(a, b),
      ensures: transaction?(%{returning: false, type: :insert, data: [a, b]}, :postgres),
      proof: ~LEAN"""
      rfl
      """
    )

    law(single(data),
      ensures:
        transaction?(%{returning: true, type: :delete, single: true, data: data}, :postgres),
      proof: ~LEAN"""
      rfl
      """
    )

    law(sqlite_return(data),
      ensures:
        transaction?(
          %{returning: true, type: :delete, single: false, maybe_single: false, data: data},
          :sqlite
        ),
      proof: ~LEAN"rfl"
    )

    law(implicit(data),
      ensures:
        transaction?(
          %{returning: false, type: :upsert, single: false, maybe_single: true, data: data},
          :sqlite
        ),
      proof: ~LEAN"""
      rfl
      """
    )

    law(direct(row),
      ensures: transaction?(%{returning: false, type: :insert, data: [row]}, :postgres) === false,
      proof: ~LEAN"""
      rfl
      """
    )

    law(plain(cols),
      ensures: conflict_sql(cols, nil) === "",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(skip(cols),
      ensures: conflict_sql(cols, {true, []}) === " ON CONFLICT DO NOTHING",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(primary(),
      ensures: conflict_sql(["id"], {false, ["id"]}) === " ON CONFLICT (\"id\") DO NOTHING",
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(fold(),
      ensures: write_column("X", :sqlite) === "x" and write_column("Name", :postgres) === "Name",
      proof: ~LEAN"""
      conv =>
        lhs
        whnf
        pattern «write_column/2» _ _
        whnf
        pattern Elixir.String.«downcase_ascii/1» _
        rw [Elixir.String.«downcase_ascii/1».eq_1]
        whnf
        rw [Elixir.String.«downcase_ascii/1».eq_1]
      rfl
      """
    )

    law(defaults(),
      ensures: write_row(%{"x" => nil}, false, :postgres) === %{},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      let key := Lynx.Term.bitstring ⟨#[120]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let input := Lynx.Term.map [(key, .atom "nil")]
      have source : Elixir.Map.«new/2» (Lynx.Dispatcher.ofTable Erlang.program.fun_table (k + 20)) input
          (.function false "Elixir.NexDbWritesTest" "-write_row/3-fun-0-" 1 #[.atom "postgres"]) = Except.ok input := by
        conv => lhs; whnf
        simp only [input, Lynx.Term.mapEntries_singleton]
        rfl
      conv =>
        lhs
        whnf
        pattern «write_row/3» _ _ _ _
        whnf
        rw [source]
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      rfl
      """
    )

    law(keep(value),
      ensures: write_row(%{"x" => value}, true, :postgres) === %{"x" => value},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern «write_row/3» _ _ _ _
        whnf
        pattern Elixir.Map.«new/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(with_binds(value, id),
      ensures:
        mutation(
          %{type: :update, schema: "s", table: "t", data: %{"x" => value}, max_affected: nil},
          nil,
          :postgres,
          " WHERE x = $2",
          [id],
          ""
        ) === {"UPDATE \"s\".\"t\" SET \"x\" = $1 WHERE x = $2", [value, id], 2},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      let key := Lynx.Term.bitstring ⟨#[120]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let input := Lynx.Term.map [(key, value)]
      have source : Elixir.Map.«new/2» (Lynx.Dispatcher.ofTable Erlang.program.fun_table (k + 20)) input
          (.function false "Elixir.NexDbWritesTest" "-write_row/3-fun-0-" 1 #[.atom "postgres"]) = Except.ok input := by
        conv => lhs; whnf
        simp only [input, Lynx.Term.mapEntries_singleton]
        rfl
      have row : «write_row/3» (Lynx.Dispatcher.ofTable Erlang.program.fun_table (k + 20)) input
          (.atom "true") (.atom "postgres") = Except.ok input := by
        conv => lhs; whnf; rw [source]
        rfl
      conv =>
        lhs
        whnf
        pattern «mutation/6» _ _ _ _ _ _ _
        whnf
        pattern «mutation_sql/2» _ _ _
        whnf
        rw [row]
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(numbered(a, b),
      ensures:
        insert(nil, %{schema: "s", table: "t"}, :postgres, ["x"], [%{"x" => a}, %{"x" => b}], nil) ===
          {"INSERT INTO \"s\".\"t\" (\"x\") VALUES ($1), ($2)", [a, b]},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(sqlite_default(),
      ensures:
        insert("_rowid_", %{schema: nil, table: "t"}, :sqlite, [], [%{}], {true, []}) ===
          {"INSERT INTO \"t\" (_rowid_) VALUES (NULL) ON CONFLICT DO NOTHING", []},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(sqlite_cap(),
      ensures:
        mutation(
          %{type: :delete, schema: "s", table: "t", max_affected: 0},
          "oid",
          :sqlite,
          "",
          [],
          " ORDER BY id"
        ) ===
          {"DELETE FROM \"s\".\"t\" WHERE oid IN (SELECT oid FROM \"s\".\"t\" ORDER BY id LIMIT 0)",
           [], 1},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(pg_cap(id),
      ensures:
        mutation(
          %{type: :delete, schema: "s", table: "t", max_affected: 1},
          nil,
          :postgres,
          " WHERE id = $1",
          [id],
          ""
        ) ===
          {"DELETE FROM \"s\".\"t\" WHERE (tableoid, ctid) IN (SELECT tableoid, ctid FROM \"s\".\"t\" WHERE id = $1 LIMIT 1)",
           [id], 1},
      proof: ~LEAN"""
      refine ⟨20, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end
