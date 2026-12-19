defmodule NexCompositionProofTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.{Conn, Query, Repo}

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

    if elem(call, 0) in [:handle_single, :cardinality_error],
      do: Code.eval_quoted(form, [], __ENV__)
  end

  laws "single row results", options: [maxHeartbeats: 2_000_000] do
    law(required_empty(total),
      ensures: elem(handle_single({:ok, [], total}, NexBase.single(%Query{})), 0) === :error,
      proof: ~LEAN"rfl"
    )

    law(optional_empty(total),
      ensures:
        handle_single({:ok, [], total}, NexBase.maybe_single(%Query{})) === {:ok, nil, total},
      proof: ~LEAN"""
      let expected := Lynx.Term.tuple #[.atom "ok", .atom "nil", total]
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(required_one(row),
      ensures: handle_single({:ok, [row]}, NexBase.single(%Query{})) === {:ok, row},
      proof: ~LEAN"""
      let expected := Lynx.Term.tuple #[.atom "ok", row]
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(optional_one(row),
      ensures: handle_single({:ok, [row], 3}, NexBase.maybe_single(%Query{})) === {:ok, row, 3},
      proof: ~LEAN"""
      let expected := Lynx.Term.tuple #[.atom "ok", row, .integer 3]
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(required_many(first, second),
      ensures:
        elem(handle_single({:ok, [first, second]}, NexBase.single(%Query{})), 0) === :error,
      proof: ~LEAN"rfl"
    )

    law(optional_many(first, second),
      ensures:
        elem(handle_single({:ok, [first, second], 2}, NexBase.maybe_single(%Query{})), 0) ===
          :error,
      proof: ~LEAN"rfl"
    )
  end

  laws "predicate composition", options: [maxHeartbeats: 4_000_000] do
    cutoff(&:erlang.binary_to_existing_atom/1)
    cutoff(&NexBase.default_conn/0)
    termination_suffix(&NexBase.not_filter/4, ~LEAN"partial_fixpoint")
    termination_suffix(&Repo.child_spec/1, ~LEAN"partial_fixpoint")

    law(chain(first, a, second, b),
      ensures:
        (%Query{} |> NexBase.eq(first, a) |> NexBase.gt(second, b)).filters === [
          {:eq, first, a},
          {:gt, second, b}
        ],
      proof: ~LEAN"""
      let xs := Lynx.Term.list [.tuple #[.atom "eq", first, a], .tuple #[.atom "gt", second, b]]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(separate(col, a, b),
      ensures:
        (%Query{} |> NexBase.eq(col, a) |> NexBase.not_filter(col, :eq, b)).filters === [
          {:eq, col, a}
        ],
      proof: ~LEAN"""
      unfold «separate:ensures/3»
      simp only [Elixir.NexBase.«not_filter/4»]
      let xs := Lynx.Term.list [.tuple #[.atom "eq", col, a]]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(negative(col, a, b),
      ensures:
        (%Query{} |> NexBase.not_filter(col, :eq, b) |> NexBase.eq(col, a)).not_filters === [
          {:eq, col, b}
        ],
      proof: ~LEAN"""
      unfold «negative:ensures/3»
      simp only [Elixir.NexBase.«not_filter/4»]
      let xs := Lynx.Term.list [.tuple #[.atom "eq", col, b]]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(child(name),
      ensures: Repo.child_spec(%Conn{name: name}).id === {Repo, name},
      proof: ~LEAN"""
      unfold «child:ensures/1»
      simp (config := {singlePass := true}) only [Elixir.NexBase.Repo.«child_spec/1»]
      let x := Lynx.Term.tuple #[.atom "Elixir.NexBase.Repo", name]
      change Erlang.erlang.«=:=/2» x x = _
      simp
      """
    )
  end

  laws "query modifiers", options: [maxHeartbeats: 4_000_000] do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&String.split/2)
    cutoff(&String.trim/1)
    cutoff(&NexBase.parse_select_col/1)

    law(sort(first, second),
      ensures:
        (%Query{} |> NexBase.order(first, :desc) |> NexBase.order(second, :asc)).order_by === [
          {:desc, first},
          {:asc, second}
        ],
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      let xs := Lynx.Term.list [.tuple #[.atom "desc", first], .tuple #[.atom "asc", second]]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(project(first, second),
      ensures: NexBase.select(%Query{}, [first, second]).select === [first, second],
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      let xs := Lynx.Term.list [first, second]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(returning(value, col),
      ensures:
        (%Query{} |> NexBase.update(%{id: value}) |> NexBase.select([col])).returning === true,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(window(left, right),
      requires: is_integer(left) and is_integer(right),
      ensures: NexBase.range(%Query{}, left, right).limit === max(0, right - left + 1),
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases left <;> simp [«window:requires/2»] at requires
      cases right <;> simp at requires
      rename_i x y
      change (do
        let n ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        let m ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        Erlang.erlang.«=:=/2» n m) = Except.ok Lynx.Term.true
      simp
      """
    )

    law(start_offset(left, right),
      requires: is_integer(left) and is_integer(right),
      ensures: NexBase.range(%Query{}, left, right).offset === max(0, left),
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      cases left <;> simp [«start_offset:requires/2»] at requires
      cases right <;> simp at requires
      rename_i x y
      change (do
        let _ ← Erlang.erlang.«max/2» (.integer 0) (.integer (y - x + 1))
        let n ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        let m ← Erlang.erlang.«max/2» (.integer 0) (.integer x)
        Erlang.erlang.«=:=/2» n m) = Except.ok Lynx.Term.true
      simp
      """
    )

    law(scoped_delete(filters),
      ensures: NexBase.delete(%Query{filters: filters}).filters === filters,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      change Erlang.erlang.«=:=/2» filters filters = _
      simp
      """
    )

    law(scoped_update(col, key, value),
      ensures:
        (%Query{}
         |> NexBase.eq(col, key)
         |> NexBase.update(%{id: value})
         |> NexBase.select([col])).filters === [{:eq, col, key}],
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      let xs := Lynx.Term.list [.tuple #[.atom "eq", col, key]]
      change Erlang.erlang.«=:=/2» xs xs = _
      simp
      """
    )

    law(payload(value, col),
      ensures:
        (%Query{} |> NexBase.update(%{id: value}) |> NexBase.select([col])).data.id === value,
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      change Erlang.erlang.«=:=/2» value value = _
      simp
      """
    )
  end
end
