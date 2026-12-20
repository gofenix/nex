defmodule NexQueryScopeProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.Query

  defp scope(q) do
    {q.table, q.conn, q.schema, q.filters, q.not_filters, q.or_filters, q.order_by, q.select,
     q.type, q.data, q.max_affected}
  end

  defp references(q), do: {q.limit_referenced_table, q.offset_referenced_table}

  laws "range scope", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(
      scope_preserved(
        table,
        conn,
        schema,
        filters,
        neg,
        groups,
        order,
        cols,
        op,
        data,
        cap,
        left,
        right
      ),
      requires: is_integer(left) and is_integer(right),
      ensures:
        scope(
          NexBase.range(
            %Query{
              table: table,
              conn: conn,
              schema: schema,
              filters: filters,
              not_filters: neg,
              or_filters: groups,
              order_by: order,
              select: cols,
              type: op,
              data: data,
              max_affected: cap
            },
            left,
            right
          )
        ) === {table, conn, schema, filters, neg, groups, order, cols, op, data, cap},
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases left <;> simp [«scope_preserved:requires/13»] at requires
      cases right <;> simp at requires
      rename_i x y
      let s := Lynx.Term.tuple #[table, conn, schema, filters, neg, groups, order, cols, op, data, cap]
      change (do
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        Erlang.erlang.«=:=/2» s s) = Except.ok Lynx.Term.true
      simp
      """
    )

    law(primary_reference(ref, other, first, second),
      requires: is_binary(ref),
      ensures:
        references(
          NexBase.range(
            %Query{limit_referenced_table: first, offset_referenced_table: second},
            0,
            1,
            foreign_table: other,
            referenced_table: ref
          )
        ) === {ref, ref},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases ref <;> simp [«primary_reference:requires/4»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(legacy_reference(ref),
      requires: is_binary(ref),
      ensures: references(NexBase.range(%Query{}, 1, 0, foreign_table: ref)) === {ref, ref},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases ref <;> simp [«legacy_reference:requires/1»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(inherit_references(lim, off, a, b),
      requires: is_integer(a) and is_integer(b),
      ensures:
        references(
          NexBase.range(%Query{limit_referenced_table: lim, offset_referenced_table: off}, a, b)
        ) === {lim, off},
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases a <;> simp [«inherit_references:requires/4»] at requires
      cases b <;> simp at requires
      rename_i x y
      let s := Lynx.Term.tuple #[lim, off]
      change (do
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        Erlang.erlang.«=:=/2» s s) = Except.ok Lynx.Term.true
      simp
      """
    )

    law(independent_references(lim, off),
      ensures:
        references(
          %Query{}
          |> NexBase.limit(8, referenced_table: lim)
          |> NexBase.offset(2, foreign_table: off)
          |> NexBase.range(1, 3)
        ) === {lim, off},
      requires: is_binary(lim),
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      cases lim <;> simp [«independent_references:requires/2»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  defp mutation(q) do
    {q.type, q.table, q.conn, q.schema, q.filters, q.order_by, q.offset, q.limit, q.max_affected,
     q.returning, q.count, q.data}
  end

  laws "scoped writes", options: [maxHeartbeats: 8_000_000, maxRecDepth: 8192] do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&String.split/2)
    cutoff(&String.trim/1)
    cutoff(&NexBase.parse_select_col/1)

    law(update_scope(table, conn, schema, id, sort, value, cap),
      ensures:
        mutation(
          %Query{table: table, conn: conn, schema: schema, max_affected: cap}
          |> NexBase.eq(:id, id)
          |> NexBase.order(sort, :desc)
          |> NexBase.range(3, 6)
          |> NexBase.update(%{value: value}, count: :exact)
          |> NexBase.select([:value])
        ) ===
          {:update, table, conn, schema, [{:eq, :id, id}], [{:desc, sort}], 3, 4, cap, true,
           :exact, %{value: value}},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(delete_scope(table, conn, schema, filters, sort, cap),
      ensures:
        mutation(
          %Query{
            table: table,
            conn: conn,
            schema: schema,
            filters: filters,
            order_by: sort,
            max_affected: cap
          }
          |> NexBase.range(1, 0)
          |> NexBase.delete()
          |> NexBase.select([:id])
        ) ===
          {:delete, table, conn, schema, filters, sort, 1, 0, cap, true, nil, nil},
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end
