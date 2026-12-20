defmodule NexDbFiltersProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.Query

  {:defmodule, _, [_, [do: {:__block__, _, source}]]} =
    Path.expand("../nex_base/lib/nex_base.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  # Lift the production WHERE and ORDER BY compilers. No law below issues
  # a SQLite :cs filter, whose recursive fallback calls compile_filters/3.
  for form <- source do
    case form do
      {:@, _, [{attr, _, _}]}
      when attr in [
             :comparisons,
             :patterns,
             :array_ops,
             :range_ops,
             :search_ops,
             :search_names,
             :sql_ops,
             :sqlite_ops,
             :basic_ops
           ] ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [{:build_where, _, _}]} ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [head, _]} ->
        {name, _, args} = if elem(head, 0) == :when, do: hd(elem(head, 2)), else: head

        if name in [
             :quote_ident,
             :count_all?,
             :build_where,
             :compile_filters,
             :unwrap_group,
             :validate_group!,
             :sql_operator,
             :comparison_sql,
             :filter_to_sql,
             :placeholder,
             :bind_params,
             :build_order,
             :order_field,
             :sort_column,
             :direction_sql,
             :nulls_sql
           ] and
             not match?([{:{}, _, [:cs, _, _]}, _, :sqlite], args) do
          Code.eval_quoted(form, [], __ENV__)
        end

      _ ->
        :ok
    end
  end

  laws "where compiler", options: [maxHeartbeats: 4_000_000, maxRecDepth: 16384] do
    cutoff(Enumerable)
    cutoff(KeyError)
    cutoff(Range)
    cutoff(&String.Chars.to_string/1)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(RuntimeError)
    cutoff(Inspect)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    cutoff(&:erlang.binary_to_existing_atom/1)
    cutoff(&:erlang.binary_to_existing_atom/2)

    law(fts_default(text),
      ensures:
        filter_to_sql({:fts, :body, text}, 3, :postgres) ===
          {"to_tsvector($3::text::regconfig, \"body\") @@ plainto_tsquery($3::text::regconfig, $4)",
           ["english", text], 5},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(null_slots(idx),
      ensures:
        {filter_to_sql({:is, :n, nil}, idx, :postgres),
         filter_to_sql({:is, :n, :unknown}, idx, :sqlite)} ===
          {{"\"n\" IS NULL", [], idx}, {"\"n\" IS NULL", [], idx}},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(membership(a, b),
      ensures:
        filter_to_sql({:in, :id, [a, b]}, 3, :postgres) === {"\"id\" IN ($3, $4)", [a, b], 5},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(clauses(a, b, c, d, e),
      ensures:
        build_where(
          %Query{}
          |> NexBase.in_list(:id, [a, b])
          |> NexBase.not_filter(:team, :equals, c)
          |> NexBase.or_filter([{:greater_than, :n, d}, {:less_than, :n, e}],
            referenced_table: "posts"
          ),
          :postgres
        ) ===
          {" WHERE \"id\" IN ($1, $2) AND NOT (\"team\" = $3) AND (\"n\" > $4 OR \"n\" < $5)",
           [a, b, c, d, e]},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(update_params(a, b, c, d, e),
      ensures:
        build_where(
          %Query{
            type: :update,
            filters: [{:in, :id, [a, b]}],
            not_filters: [{:eq, :team, c}],
            or_filters: [[{:gt, :n, d}, {:lt, :n, e}]]
          },
          :postgres,
          3
        ) ===
          {" WHERE \"id\" IN ($3, $4) AND NOT (\"team\" = $5) AND (\"n\" > $6 OR \"n\" < $7)",
           [a, b, c, d, e]},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(read_delete(a, b, c),
      ensures:
        build_where(
          %Query{
            type: :delete,
            filters: [{:eq, :id, a}],
            or_filters: [[{:lt, :n, b}, {:gt, :n, c}]]
          },
          :postgres
        ) ===
          build_where(
            %Query{filters: [{:eq, :id, a}], or_filters: [[{:lt, :n, b}, {:gt, :n, c}]]},
            :postgres
          ),
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(sqlite_slots(i, a, b),
      requires: is_integer(i),
      ensures:
        filter_to_sql({:in, :id, [a, b]}, i, :sqlite) === {"\"id\" IN (?, ?)", [a, b], i + 2},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases i <;> simp [«sqlite_slots:requires/3»] at requires
      rename_i x
      change Erlang.erlang.«=:=/2» (.tuple #[_, .list [a,b], .integer (x + 1 + 1)]) (.tuple #[_, .list [a,b], .integer (x + 2)]) = _
      rw [Int.add_assoc]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(accumulator(prior, a, b, c),
      ensures:
        compile_filters([{:in, :id, [a, b]}, {:lt, :n, c}], {[prior], 2}, :postgres) ===
          {["\"id\" IN ($2, $3)", "\"n\" < $4"], {[c, b, a, prior], 5}},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(empty_group(idx),
      ensures: build_where(%Query{or_filters: [[]]}, :postgres, idx) === {" WHERE 1 = 0", []},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(sqlite_boolean(idx),
      ensures:
        build_where(
          %Query{
            type: :delete,
            filters: [{:eq, :live, true}],
            not_filters: [{:eq, :hidden, false}]
          },
          :sqlite,
          idx
        ) ===
          {" WHERE \"live\" = ? AND NOT (\"hidden\" = ?)", [1, 0]},
      requires: is_integer(idx),
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases idx <;> simp [«sqlite_boolean:requires/1»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  # Lift the [source, label] branch after splitting and trimming the alias.
  [alias_sql] =
    for {:defp, _,
         [{:when, _, [{:quote_select_field, _, _}, _]}, [do: {:case, _, [_, [do: clauses]]}]]} <-
          source,
        {:->, _, [[[{:source, _, _}, {:label, _, _}]], body]} <- clauses,
        do: body

  defp alias_sql(source, label), do: unquote(alias_sql)

  laws "order SQL", options: [maxHeartbeats: 4_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(KeyError)
    cutoff(Range)
    cutoff(&String.Chars.to_string/1)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(RuntimeError)
    cutoff(Inspect)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&String.downcase/1)

    law(named_columns(),
      ensures:
        {alias_sql("count(*)", "total"), alias_sql("COUNT(*)", "n"),
         alias_sql("owner", "full\"name")} ===
          {"count(*) AS \"total\"", "COUNT(*) AS \"n\"", "\"owner\" AS \"full\"\"name\""},
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(sort_sql(ref),
      ensures:
        build_order([]) === "" and
          build_order([
            {{:desc, :score, [nulls_first: true]}, referenced_table: ref},
            {:asc, :id, [nulls_last: true]}
          ]) ===
            " ORDER BY \"score\" DESC NULLS FIRST, \"id\" ASC NULLS LAST",
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  defp projection(q), do: {q.conn.name, q.table, q.schema, q.select, q.count, q.head}

  laws "builder normalization", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(&:erlang.binary_to_existing_atom/1)
    cutoff(&:erlang.binary_to_existing_atom/2)
    cutoff(ArgumentError)
    cutoff(Exception)
    cutoff(KeyError)
    cutoff(RuntimeError)
    cutoff(Inspect)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&String.split/2)
    cutoff(&String.trim/1)
    cutoff(&NexBase.parse_select_col/1)

    law(empty_or(scope),
      ensures: NexBase.or_filter(%Query{or_filters: scope}, []) === %Query{or_filters: scope},
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(aliases(col, value),
      ensures:
        (%Query{}
         |> NexBase.filter(col, :contained_by, [value])
         |> NexBase.filter(col, :full_text_search, [value])
         |> NexBase.filter(col, :greater_than_or_equal, [value])).filters ===
          [{:cd, col, [value]}, {:fts, col, [value]}, {:gte, col, [value]}],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(match_map(col, value, other),
      ensures:
        (%Query{} |> NexBase.eq(col, value) |> NexBase.match(%{id: other})).filters ===
          [{:eq, col, value}, {:eq, :id, other}],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern Elixir.NexBase.«match/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(any_all(col, a, b),
      ensures:
        (%Query{}
         |> NexBase.like_any_of(col, [a, b])
         |> NexBase.ilike_any_of(col, [b, a])).or_filters ===
          [[{:like, col, a}, {:like, col, b}], [{:ilike, col, b}, {:ilike, col, a}]],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(all_of(col, a, b),
      ensures:
        (%Query{}
         |> NexBase.like_all_of(col, [a, b])
         |> NexBase.ilike_all_of(col, [b, a])).filters ===
          [{:like, col, a}, {:like, col, b}, {:ilike, col, b}, {:ilike, col, a}],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(group(col, a, b),
      ensures:
        NexBase.or_filter(%Query{}, [{:less_than, col, a}, {:name, b}], referenced_table: "posts").or_filters ===
          [{[{:lt, col, a}, {:eq, :name, b}], referenced_table: "posts"}],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(search(col, term),
      ensures:
        (%Query{}
         |> NexBase.text_search(col, term)
         |> NexBase.text_search(col, term, type: :websearch, config: "simple")
         |> NexBase.text_search(col, term, type: :phrase)).filters ===
          [
            {:plfts, {col, "english"}, term},
            {:wfts, {col, "simple"}, term},
            {:phfts, {col, "english"}, term}
          ],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(schema_projection(conn, col),
      ensures:
        projection(
          NexBase.schema(%NexBase.Conn{name: conn}, "tenant").("t")
          |> NexBase.select([col], count: :planned, head: true)
        ) === {conn, "t", "tenant", [col], :planned, true},
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(order_opts(first, second),
      ensures:
        (%Query{}
         |> NexBase.order(first, ascending: false, nulls_first: true, referenced_table: "owners")
         |> NexBase.order(second, :asc)).order_by ===
          [{{:desc, first, [nulls_first: true]}, referenced_table: "owners"}, {:asc, second}],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(null_and_not_in(col, a, b),
      ensures:
        (%Query{} |> NexBase.is_not_null(col) |> NexBase.not_in_list(col, [a, b])).not_filters ===
          [{:is, col, nil}, {:in, col, [a, b]}],
      proof: ~LEAN"""
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end
