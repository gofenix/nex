defmodule NexDatabaseProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.Query

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../nex_base/lib/nex_base.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = form <- body do
    call =
      case head do
        {:when, _, [call | _]} -> call
        call -> call
      end

    case call do
      {name, _, _} when name in [:handle_single, :cardinality_error, :mutation_result] ->
        Code.eval_quoted(form, [], __ENV__)

      {:count_sql, _, [_, _, _, adapter]} when adapter in [:sqlite, :postgres] ->
        Code.eval_quoted(form, [], __ENV__)

      {:placeholder, _, [_, :sqlite]} ->
        Code.eval_quoted(form, [], __ENV__)

      {:filter_to_sql, _, [{:{}, _, [:in, _, []]}, _, _]} ->
        Code.eval_quoted(form, [], __ENV__)

      {:mutation_data, _, _} when elem(head, 0) == :when ->
        Code.eval_quoted(form, [], __ENV__)

      {:returned_mutation, _, [_, false, _]} ->
        Code.eval_quoted(form, [], __ENV__)

      {:select_page, _, [{:%{}, _, [head: true]}, _]} ->
        Code.eval_quoted(form, [], __ENV__)

      _ ->
        :ok
    end
  end

  laws "SQL fragments", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(&String.Chars.to_string/1)

    law(sqlite_count(mode, params, table),
      ensures:
        count_sql(mode, {"items", " WHERE id = ?", params}, table, :sqlite) ===
          {"SELECT COUNT(*) FROM items WHERE id = ?", params},
      proof: ~LEAN"""
      have same (x : Lynx.Term) : Erlang.erlang.«=:=/2» x x = Except.ok Lynx.Term.true := by simp
      change Erlang.erlang.«=:=/2» (.tuple #[_, params]) (.tuple #[_, params]) = _
      apply same
      """
    )

    law(postgres_count(params, table),
      ensures:
        count_sql(:exact, {"tenant.items", " WHERE id = $1", params}, table, :postgres) ===
          {"SELECT COUNT(*) FROM tenant.items WHERE id = $1", params},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(postgres_estimates(params, table),
      ensures:
        {count_sql(:planned, {"tenant.items", " WHERE id = $1", params}, table, :postgres),
         count_sql(:estimated, {"tenant.items", " WHERE id = $1", params}, table, :postgres)} ===
          {{"EXPLAIN (FORMAT JSON) SELECT * FROM tenant.items WHERE id = $1", params},
           {"EXPLAIN (FORMAT JSON) SELECT * FROM tenant.items WHERE id = $1", params}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(empty_membership(col, idx, adapter),
      ensures:
        filter_to_sql(hd(NexBase.in_list(%Query{}, col, []).filters), idx, adapter) ===
          {"1 = 0", [], idx},
      proof: ~LEAN"""
      change Erlang.erlang.«=:=/2» (.tuple #[_, .list [], idx]) (.tuple #[_, .list [], idx]) = _
      simp
      """
    )

    law(head_page(limit, offset, adapter),
      ensures: select_page(%Query{head: true, limit: limit, offset: offset}, adapter) === "",
      proof: ~LEAN"rfl"
    )

    law(sqlite(idx), ensures: placeholder(idx, :sqlite) === "?", proof: ~LEAN"rfl")
  end

  laws "caps and options", options: [maxHeartbeats: 6_000_000] do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(cap(n),
      requires: is_integer(n) and n >= 0,
      ensures:
        (%Query{}
         |> NexBase.max_affected(n)
         |> NexBase.delete()
         |> NexBase.rollback()).max_affected === n,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases n <;> simp [«cap:requires/1»] at requires
      rename_i x
      have h : Erlang.erlang.«>=/2» (.integer x) (.integer 0) = Except.ok Lynx.Term.true := by simp [requires]
      unfold «cap:ensures/1» Elixir.NexBase.«max_affected/2»
      simp only [Lynx.apply, h]
      change Erlang.erlang.«=:=/2» (.integer x) (.integer x) = _
      simp
      """
    )

    law(page(n),
      requires: is_integer(n) and n >= 0,
      ensures:
        (%Query{} |> NexBase.limit(n) |> NexBase.single() |> NexBase.maybe_single()).limit === n,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases n <;> simp [«page:requires/1»] at requires
      rename_i x
      have h : Erlang.erlang.«>=/2» (.integer x) (.integer 0) = Except.ok Lynx.Term.true := by simp [requires]
      unfold «page:ensures/1» Elixir.NexBase.«limit/2» Elixir.NexBase.«limit/3»
      simp only [Lynx.apply, h]
      change Erlang.erlang.«=:=/2» (.integer x) (.integer x) = _
      simp
      """
    )

    law(options(key),
      ensures:
        NexBase.upsert(%Query{}, %{id: 1},
          on_conflict: key,
          ignore_duplicates: true,
          default_to_null: false
        ).upsert_opts === [on_conflict: key, ignore_duplicates: true, default_to_null: false],
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      let opts := Lynx.Term.list [.tuple #[.atom "on_conflict", key], .tuple #[.atom "ignore_duplicates", .atom "true"], .tuple #[.atom "default_to_null", .atom "false"]]
      change Erlang.erlang.«=:=/2» opts opts = _
      simp
      """
    )
  end

  laws "mutation cardinality", options: [maxHeartbeats: 4_000_000] do
    law(no_return(count, names),
      ensures:
        mutation_result(
          returned_mutation(%{num_rows: count}, false, names),
          NexBase.count(%Query{})
        ) === {:ok, %{count: count}, count},
      proof: ~LEAN"""
      let result := Lynx.Term.tuple #[.atom "ok", .map [(.atom "count", count)], count]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )

    law(empty_rows(count),
      ensures: mutation_result({count, []}, NexBase.single(%Query{})) === {:ok, %{count: count}},
      proof: ~LEAN"""
      let result := Lynx.Term.tuple #[.atom "ok", .map [(.atom "count", count)]]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )

    law(required_returning(count),
      ensures:
        elem(mutation_result({count, []}, NexBase.single(%Query{returning: true})), 0) === :error,
      proof: ~LEAN"rfl"
    )

    law(optional_returning(count),
      ensures:
        mutation_result({count, []}, NexBase.maybe_single(%Query{returning: true, count: :exact})) ===
          {:ok, nil, count},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(both_empty(count),
      ensures:
        elem(
          handle_single(
            {:ok, %{count: count, data: []}, count},
            NexBase.maybe_single(NexBase.single(%Query{}))
          ),
          0
        ) === :error,
      proof: ~LEAN"rfl"
    )

    law(one(row, count),
      ensures:
        handle_single({:ok, %{count: count, data: [row]}, count}, NexBase.single(%Query{})) ===
          {:ok, row, count},
      proof: ~LEAN"""
      let result := Lynx.Term.tuple #[.atom "ok", row, count]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )

    law(many(a, b, count),
      ensures:
        elem(
          handle_single(
            {:ok, %{count: count, data: [a, b]}, count},
            NexBase.maybe_single(%Query{})
          ),
          0
        ) === :error,
      proof: ~LEAN"rfl"
    )
  end

  [rollback_case] =
    for {:def, _,
         [
           {:run, _, [{:=, _, [{:%, _, [_, {:%{}, _, [rollback: true]}]}, _]}]},
           [do: {:__block__, _, statements}]
         ]} <- body do
      {:case, _, [{:result, _, _}, _]} = List.last(statements)
    end

  Code.eval_quoted(
    quote do
      defp rollback_result(var!(tag), var!(result)), do: unquote(rollback_case)
    end,
    [],
    __ENV__
  )

  laws "rollback result" do
    law(rollback_ok(tag, value),
      ensures: rollback_result(tag, {:error, {tag, {:ok, value}}}) === {:ok, value},
      proof: ~LEAN"""
      have h : Erlang.erlang.«=:=/2» tag tag = Except.ok Lynx.Term.true := by simp
      simp only [«rollback_ok:ensures/2», «rollback_result/2», h]
      let result := Lynx.Term.tuple #[.atom "ok", value]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )

    law(rollback_error(tag, value),
      ensures: rollback_result(tag, {:error, {tag, {:error, value}}}) === {:error, value},
      proof: ~LEAN"""
      have h : Erlang.erlang.«=:=/2» tag tag = Except.ok Lynx.Term.true := by simp
      simp only [«rollback_error:ensures/2», «rollback_result/2», h]
      let result := Lynx.Term.tuple #[.atom "error", value]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )

    law(unrelated(reason),
      ensures: rollback_result(:tag, {:error, {:other, reason}}) === {:error, {:other, reason}},
      proof: ~LEAN"""
      let result := Lynx.Term.tuple #[.atom "error", .tuple #[.atom "other", reason]]
      change Erlang.erlang.«=:=/2» result result = _
      simp
      """
    )
  end
end
