defmodule NexBaseProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.Query

  laws "query flags", options: [maxHeartbeats: 2_000_000] do
    law(from_conn(adapter),
      ensures: NexBase.from(%NexBase.Conn{adapter: adapter}, "items").conn.adapter === adapter,
      proof: ~LEAN"change Erlang.erlang.«=:=/2» adapter adapter = _; simp"
    )

    law(count(old),
      ensures: NexBase.count(%Query{count: old}).count === :exact,
      proof: ~LEAN"rfl"
    )

    law(adapter(value),
      ensures: NexBase.adapter(%NexBase.Conn{adapter: value}) === value,
      proof: ~LEAN"change Erlang.erlang.«=:=/2» value value = _; simp"
    )

    law(single(old),
      ensures:
        NexBase.single(%Query{single: old, limit: nil}).single === true and
          NexBase.single(%Query{single: old, limit: nil}).limit === 2,
      proof: ~LEAN"rfl"
    )

    law(maybe_single(old),
      ensures:
        NexBase.maybe_single(%Query{maybe_single: old, limit: nil}).maybe_single === true and
          NexBase.maybe_single(%Query{maybe_single: old, limit: nil}).limit === 2,
      proof: ~LEAN"rfl"
    )

    law(explicit_page(offset),
      ensures:
        NexBase.single(%Query{limit: 1, offset: offset}).limit === 1 and
          NexBase.maybe_single(%Query{limit: 0, offset: offset}).limit === 0,
      proof: ~LEAN"rfl"
    )

    law(rollback(old),
      ensures: NexBase.rollback(%Query{rollback: old}).rollback === true,
      proof: ~LEAN"rfl"
    )

    law(throw_on_error(old),
      ensures: NexBase.throw_on_error(%Query{throw_on_error: old}).throw_on_error === true,
      proof: ~LEAN"rfl"
    )

    law(csv(old),
      ensures: NexBase.csv(%Query{csv: old}).csv === true,
      proof: ~LEAN"rfl"
    )

    law(geojson(old),
      ensures: NexBase.geojson(%Query{geojson: old}).geojson === true,
      proof: ~LEAN"rfl"
    )
  end

  laws "filters", options: [maxHeartbeats: 2_000_000] do
    for {name, op} <- [
          eq: :eq,
          neq: :neq,
          gt: :gt,
          lt: :lt,
          gte: :gte,
          lte: :lte,
          is: :is,
          like: :like,
          nlike: :nlike,
          ilike: :ilike,
          nilike: :nilike,
          contains: :cs,
          contained_in: :cd,
          contained_by: :cd,
          overlaps: :ov,
          range_lt: :sl,
          range_gt: :sr,
          range_gte: :nxl,
          range_lte: :nxr,
          range_adjacent: :adj
        ] do
      statement =
        quote do
          law(unquote(name)(column, value),
            ensures:
              NexBase.unquote(name)(%Query{filters: []}, column, value).filters === [
                {unquote(op), column, value}
              ],
            proof:
              unquote(
                {:sigil_LEAN, [],
                 [
                   {:<<>>, [],
                    [
                      "let x := Lynx.Term.list [.tuple #[.atom \"#{op}\", column, value]]; change Erlang.erlang.«=:=/2» x x = _; simp"
                    ]},
                   []
                 ]}
              )
          )
        end

      Code.eval_quoted(statement, [], __ENV__)
    end
  end

  laws "pagination", options: [maxHeartbeats: 2_000_000] do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(range(left, right),
      requires: is_integer(left) and is_integer(right),
      ensures:
        NexBase.range(
          %Query{
            limit: nil,
            offset: nil,
            limit_referenced_table: nil,
            offset_referenced_table: nil
          },
          left,
          right
        ).limit >= 0,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases left <;> simp [«range:requires/2»] at requires
      cases right <;> simp at requires
      rename_i x y
      change (do
        let limit ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        Erlang.erlang.«>=/2» limit (.integer 0)) = Except.ok Lynx.Term.true
      simp
      omega
      """
    )

    law(offset(left, right),
      requires: is_integer(left) and is_integer(right),
      ensures:
        NexBase.range(
          %Query{
            limit: nil,
            offset: nil,
            limit_referenced_table: nil,
            offset_referenced_table: nil
          },
          left,
          right
        ).offset >= 0,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases left <;> simp [«offset:requires/2»] at requires
      cases right <;> simp at requires
      rename_i x y
      change (do
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let limit ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        Erlang.erlang.«>=/2» limit (.integer 0)) = Except.ok Lynx.Term.true
      simp
      omega
      """
    )

    law(delete(old),
      ensures: NexBase.delete(%Query{type: old}).type === :delete,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(update(old),
      ensures: NexBase.update(%Query{type: old, data: nil}, %{id: 1}).type === :update,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(insert(old),
      ensures:
        NexBase.insert(%Query{type: old, data: nil, default_to_null: nil}, %{id: 1}).type ===
          :insert,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(upsert(old),
      ensures:
        NexBase.upsert(%Query{type: old, data: nil, default_to_null: nil, upsert_opts: []}, %{
          id: 1
        }).type === :upsert,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )
  end
end
