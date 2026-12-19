defmodule NexConsumptionProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  flash = source.("flash")

  for {:@, _, [{key, _, _}]} = attr <- flash,
      key in [:messages, :versions],
      do: Code.eval_quoted(attr, [], __ENV__)

  for {file, name, args} <- [
        {source.("session"), :update, [:data, :key, :default, :fun]},
        {source.("session"), :pop, [:data, :key, :default]},
        {flash, :remove, [:data, :keys]}
      ] do
    [{_, _, [_, [do: {_, _, [_, _, {:fn, _, [{:->, _, [[{:data, _, _}], callback]}]}]}]]}] =
      Enum.filter(file, &match?({kind, _, [{^name, _, _}, _]} when kind in [:def, :defp], &1))

    callback =
      if name == :remove do
        {:__block__, meta, [messages, versions, {:=, _, [{:keys, _, _}, {:for, _, _}]}, result]} =
          callback

        {:__block__, meta, [messages, versions, result]}
      else
        callback
      end

    params = Enum.map(args, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], params}, [do: callback]]}, [], __ENV__)
  end

  defp twice(data, fallback) do
    {:write, updated, first} = pop(data, :notice, fallback)
    {first, updated, pop(updated, :notice, fallback)}
  end

  laws "serialized session pops" do
    law(single(value, user, fallback),
      ensures:
        twice(%{notice: value, user: user}, fallback) ===
          {value, %{user: user}, {:keep, fallback}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(missing(user, fallback),
      ensures: pop(%{user: user}, :notice, fallback) === {:keep, fallback},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  laws "session updates" do
    law(existing(value, user, fallback),
      ensures:
        update(%{notice: value, user: user}, :notice, fallback, &{:seen, &1}) ===
          {:write, %{notice: {:seen, value}, user: user}, {:seen, value}},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(new(user, fallback),
      ensures:
        update(%{account: user}, :notice, fallback, &{:seen, &1}) ===
          {:write, %{account: user, notice: {:seen, fallback}}, {:seen, fallback}},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  defp both(data) do
    {:write, updated, first} = remove(data, [:info])
    {first, updated, remove(updated, [])}
  end

  laws "serialized flash consumption" do
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&IO.warn/1)
    cutoff(&Enum.to_list/1)

    termination_suffix(&Map.drop/2, ~LEAN"partial_fixpoint")
    cutoff(&Map.take/2)

    law(no_selection(value, user),
      ensures:
        remove(%{:user => user, @messages => %{info: value}, @versions => %{info: 2}}, []) ===
          {:keep, %{}},
      proof: ~LEAN"""
      rfl
      """
    )

    law(pop_all(value, user, version),
      ensures:
        both(%{:user => user, @messages => %{info: value}, @versions => %{info: version}}) ===
          {%{info: value}, %{user: user}, {:keep, %{}}},
      proof: ~LEAN"""
      let selected : Lynx.Term := .map [(.atom "info",value)]
      let data : Lynx.Term := .map [(.atom "user",user),(.atom "__nex_flash__",selected),(.atom "__nex_flash_versions__",.map [(.atom "info",version)])]
      let keys : Lynx.Term := .list [.atom "__nex_flash__", .atom "__nex_flash_versions__"]
      have h : «remove/2» data (.list [.atom "info"]) = Except.ok (.tuple #[.atom "write", .map [(.atom "user",user)], selected]) := by
        change (do
          let updated ← Elixir.Map.«drop/2» data keys
          pure (Lynx.Term.tuple #[.atom "write", updated, selected])) = _
        rw [Elixir.Map.«drop/2».eq_def]
        rfl
      simp only [«pop_all:ensures/3», «both/1», pure_bind]
      rw [h]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end
